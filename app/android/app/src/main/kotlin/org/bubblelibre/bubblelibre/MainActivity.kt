package org.bubblelibre.bubblelibre

import android.Manifest
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.media.AudioManager
import android.media.ToneGenerator
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.provider.DocumentsContract
import android.provider.Settings
import android.util.Log
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileNotFoundException
import java.io.IOException
import java.util.concurrent.Executors

private const val pickRequest = 4711

class MainActivity : FlutterActivity() {
    private val handler = Handler(Looper.getMainLooper())
    private val io = Executors.newSingleThreadExecutor()
    private var pendingPick: MethodChannel.Result? = null

    // The backup folder: the picked tree URI, with BubbleLibre/ (and BubbleLibre/Backups/) inside it.
    private val xlsx = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"

    private fun children(tree: Uri, parentId: String): List<Triple<String, String, String>> {
        val out = ArrayList<Triple<String, String, String>>()
        val cols = arrayOf(DocumentsContract.Document.COLUMN_DOCUMENT_ID, DocumentsContract.Document.COLUMN_DISPLAY_NAME, DocumentsContract.Document.COLUMN_MIME_TYPE)
        contentResolver.query(DocumentsContract.buildChildDocumentsUriUsingTree(tree, parentId), cols, null, null, null)?.use {
            while (it.moveToNext()) out.add(Triple(it.getString(0), it.getString(1), it.getString(2)))
        } ?: throw FileNotFoundException("no listing")
        return out
    }

    /** Each name in the folder with when it was last saved, in ms; null when the provider doesn't say. */
    private fun times(tree: Uri, parentId: String): Map<String, Long?> {
        val out = HashMap<String, Long?>()
        val cols = arrayOf(DocumentsContract.Document.COLUMN_DISPLAY_NAME, DocumentsContract.Document.COLUMN_LAST_MODIFIED)
        contentResolver.query(DocumentsContract.buildChildDocumentsUriUsingTree(tree, parentId), cols, null, null, null)?.use {
            val name = it.getColumnIndexOrThrow(cols[0])
            val at = it.getColumnIndex(cols[1])
            while (it.moveToNext()) out[it.getString(name)] = if (at < 0 || it.isNull(at)) null else it.getLong(at)
        } ?: throw FileNotFoundException("no listing")
        return out
    }

    private fun displayName(tree: Uri, docId: String): String =
        contentResolver.query(DocumentsContract.buildDocumentUriUsingTree(tree, docId), arrayOf(DocumentsContract.Document.COLUMN_DISPLAY_NAME), null, null, null)?.use {
            if (it.moveToFirst()) it.getString(0) else null
        } ?: throw FileNotFoundException("folder is gone")

    private fun docUri(tree: Uri, docId: String) = DocumentsContract.buildDocumentUriUsingTree(tree, docId)

    private fun ensureDir(tree: Uri, parentId: String, name: String): String {
        children(tree, parentId).firstOrNull { it.second == name && it.third == DocumentsContract.Document.MIME_TYPE_DIR }?.let { return it.first }
        val made = DocumentsContract.createDocument(contentResolver, docUri(tree, parentId), DocumentsContract.Document.MIME_TYPE_DIR, name)
            ?: throw FileNotFoundException("cannot create $name")
        return DocumentsContract.getDocumentId(made)
    }

    /** The BubbleLibre folder's document id, unless the picked folder is itself called BubbleLibre. */
    private fun bubbleDir(tree: Uri): String {
        val root = DocumentsContract.getTreeDocumentId(tree)
        return if (displayName(tree, root) == "BubbleLibre") root else ensureDir(tree, root, "BubbleLibre")
    }

    private fun dirFor(tree: Uri, sub: String): String {
        val b = bubbleDir(tree)
        return if (sub == "Backups") ensureDir(tree, b, "Backups") else b
    }

    private fun findFile(tree: Uri, dir: String, name: String) = children(tree, dir).firstOrNull { it.second == name && it.third != DocumentsContract.Document.MIME_TYPE_DIR }?.first

    private fun copyIn(from: File, to: Uri) {
        from.inputStream().use { i -> (contentResolver.openOutputStream(to, "w") ?: throw IOException("cannot open")).use { o -> i.copyTo(o) } }
    }

    private fun rename(uri: Uri, name: String): Uri? = try {
        DocumentsContract.renameDocument(contentResolver, uri, name)
    } catch (e: Exception) {
        null // any failure: the caller puts the old copy back
    }

    private fun drop(tree: Uri, dir: String, name: String) {
        findFile(tree, dir, name)?.let { DocumentsContract.deleteDocument(contentResolver, docUri(tree, it)) }
    }

    /**
     * Writes [src] (already whole on the phone) into the existing <name>, so the provider keeps the same document (Drive:
     * same link and version history). A kill mid-copy can leave it broken until the next write; Dart remembers that.
     */
    private fun writeFile(tree: Uri, dir: String, name: String, src: File) {
        val old = "$name.old"
        // An older build's kill or failed rename can leave only <name>.old: it is the good copy, so bring it back first.
        if (findFile(tree, dir, name) == null) findFile(tree, dir, old)?.let {
            rename(docUri(tree, it), name) ?: throw IOException("cannot restore $old")
        }
        drop(tree, dir, old)
        drop(tree, dir, "$name.partial")
        val cur = findFile(tree, dir, name)
        if (cur == null) {
            val made = DocumentsContract.createDocument(contentResolver, docUri(tree, dir), xlsx, name) ?: throw IOException("cannot create file")
            copyIn(src, made)
            return
        }
        // Never plain "w" on an existing file: some providers do not truncate, and stale trailing bytes break an xlsx.
        // A refused open writes nothing, so any refusal moves on; once open, copy failures are real (io).
        for (mode in listOf("wt", "rwt")) {
            val out = try {
                contentResolver.openOutputStream(docUri(tree, cur), mode)
            } catch (e: SecurityException) {
                throw e
            } catch (e: Exception) {
                Log.i("BubbleLibre", "folder refused mode $mode: ${e.javaClass.simpleName}")
                null
            } ?: continue
            src.inputStream().use { i -> out.use { i.copyTo(it) } }
            return
        }
        swapIn(tree, dir, name, src)
    }

    /** For a provider that refuses both truncating modes: write <name>.partial whole, then swap it in through <name>.old. */
    private fun swapIn(tree: Uri, dir: String, name: String, src: File) {
        val partial = "$name.partial"
        val old = "$name.old"
        val p = DocumentsContract.createDocument(contentResolver, docUri(tree, dir), "application/octet-stream", partial)
            ?: throw IOException("cannot create $partial")
        try {
            copyIn(src, p)
            // A kill mid-swap leaves a whole <name>.old or <name>.partial, never a truncated <name>; the next run writes again.
            val cur = findFile(tree, dir, name)
            if (cur != null) {
                rename(docUri(tree, cur), old) ?: throw IOException("this folder cannot rename files")
                if (rename(p, name) == null) {
                    findFile(tree, dir, old)?.let { rename(docUri(tree, it), name) }
                    throw IOException("this folder cannot rename files")
                }
                drop(tree, dir, old)
            } else if (rename(p, name) == null) {
                throw IOException("this folder cannot rename files")
            }
        } catch (e: Exception) {
            try { drop(tree, dir, partial) } catch (_: Exception) {}
            throw e
        }
    }

    /** 'Phone storage › Documents › BubbleLibre' or '<provider app> › <picked folder> › BubbleLibre'. */
    private fun describe(tree: Uri): Map<String, Any> {
        if (contentResolver.persistedUriPermissions.none { it.uri == tree && it.isReadPermission && it.isWritePermission }) throw SecurityException("permission gone")
        val root = DocumentsContract.getTreeDocumentId(tree)
        val local = tree.authority == "com.android.externalstorage.documents"
        val parts = ArrayList<String>()
        if (local) {
            parts.add("Phone storage")
            parts.addAll(root.substringAfter(':', "").split('/').filter { it.isNotEmpty() })
        } else {
            parts.add(tree.authority?.let { packageManager.resolveContentProvider(it, 0)?.loadLabel(packageManager)?.toString() } ?: tree.authority ?: "Another app")
            parts.add(displayName(tree, root))
        }
        if (parts.last() != "BubbleLibre") parts.add("BubbleLibre")
        // the phone's own providers; any other app's folder (Drive, OneDrive, ...) counts as the cloud
        val onPhone = local || tree.authority in setOf("com.android.providers.downloads.documents", "com.android.providers.media.documents")
        return mapOf("where" to parts.joinToString(" › "), "cloud" to !onPhone)
    }

    private fun folderCall(method: String, args: Map<*, *>): Any? {
        val tree = Uri.parse(args["uri"] as String)
        if (contentResolver.persistedUriPermissions.none { it.uri == tree && it.isReadPermission && it.isWritePermission }) throw SecurityException("permission gone")
        val sub = args["sub"] as String
        val name = args["name"] as String
        val dir = try { dirFor(tree, sub) } catch (e: IOException) { throw SecurityException(e.message) } // the folder cannot be reached: lost
        return when (method) {
            "write" -> { writeFile(tree, dir, name, File(args["src"] as String)); null }
            "list" -> children(tree, dir).filter { it.third != DocumentsContract.Document.MIME_TYPE_DIR }.map { it.second }
            "listTimes" -> times(tree, dir)
            "delete" -> { drop(tree, dir, name); null }
            "rename" -> {
                val id = findFile(tree, dir, name) ?: throw FileNotFoundException(name)
                rename(docUri(tree, id), args["to"] as String) ?: throw IOException("cannot rename")
                null
            }
            "copyOut" -> {
                val id = findFile(tree, dir, name) ?: throw FileNotFoundException(name)
                (contentResolver.openInputStream(docUri(tree, id)) ?: throw FileNotFoundException(name)).use { i -> File(args["dest"] as String).outputStream().use { i.copyTo(it) } }
                null
            }
            else -> throw IllegalArgumentException(method)
        }
    }

    /** The BubbleLibre folder's document uri, found on the executor; [show] then runs on the main thread, as starting an activity needs. */
    private fun openCall(tree: Uri): Uri {
        if (contentResolver.persistedUriPermissions.none { it.uri == tree && it.isReadPermission && it.isWritePermission }) throw SecurityException("permission gone")
        return try { docUri(tree, bubbleDir(tree)) } catch (e: IOException) { throw SecurityException(e.message) }
    }

    /** 'folder' when a files app shows the folder, 'app' when only the provider's own app opened, else 'none'. */
    private fun show(dir: Uri): String {
        try {
            startActivity(Intent(Intent.ACTION_VIEW).setDataAndType(dir, DocumentsContract.Document.MIME_TYPE_DIR).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION))
            return "folder"
        } catch (_: RuntimeException) {} // runs on main outside runFolder: nothing may escape, any failure falls through
        try {
            val launch = dir.authority?.let { packageManager.resolveContentProvider(it, 0)?.packageName }?.let { packageManager.getLaunchIntentForPackage(it) }
            if (launch != null) { startActivity(launch); return "app" }
        } catch (_: RuntimeException) {}
        return "none"
    }

    private fun runFolder(result: MethodChannel.Result, after: (Any?) -> Any? = { it }, work: () -> Any?) {
        io.execute {
            try {
                val v = work()
                handler.post { result.success(after(v)) }
            } catch (e: SecurityException) {
                handler.post { result.error("lost", e.message, null) }
            } catch (e: IOException) {
                handler.post { result.error("io", e.message, null) }
            } catch (e: RuntimeException) {
                handler.post { result.error("io", e.message, null) }
            }
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != pickRequest) return super.onActivityResult(requestCode, resultCode, data)
        val result = pendingPick ?: return
        pendingPick = null
        val tree = data?.data
        if (resultCode != RESULT_OK || tree == null) return result.success(null)
        runFolder(result) {
            contentResolver.takePersistableUriPermission(tree, Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
            try {
                bubbleDir(tree)
                mapOf("uri" to tree.toString(), "name" to displayName(tree, DocumentsContract.getTreeDocumentId(tree)))
            } catch (e: IOException) {
                throw SecurityException(e.message)
            }
        }
    }

    private fun vibrate(pattern: LongArray) {
        val vibrator = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            (getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as VibratorManager).defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            vibrator.vibrate(VibrationEffect.createWaveform(pattern, -1))
        } else {
            @Suppress("DEPRECATION")
            vibrator.vibrate(pattern, -1)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "bubblelibre/app")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "version" -> {
                        val info = packageManager.getPackageInfo(packageName, 0)
                        val code = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                            info.longVersionCode
                        } else {
                            @Suppress("DEPRECATION")
                            info.versionCode.toLong()
                        }
                        result.success("${info.versionName} ($code)")
                    }
                    "cameraPermission" -> result.success(
                        if (checkSelfPermission(Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED) "allowed"
                        else if (shouldShowRequestPermissionRationale(Manifest.permission.CAMERA)) "ask"
                        else "settings",
                    )
                    "openSettings" -> try {
                        startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", packageName, null)))
                        result.success(null)
                    } catch (e: ActivityNotFoundException) {
                        result.error("openSettings", e.message, null)
                    }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "bubblelibre/folder")
            .setMethodCallHandler { call, result ->
                if (call.method == "pick") {
                    if (pendingPick != null) return@setMethodCallHandler result.error("busy", "already picking", null)
                    try {
                        pendingPick = result
                        startActivityForResult(
                            Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).addFlags(
                                Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION or Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION,
                            ),
                            pickRequest,
                        )
                    } catch (e: ActivityNotFoundException) {
                        pendingPick = null
                        result.error("pick", e.message, null)
                    }
                } else if (call.method == "release") {
                    try {
                        contentResolver.releasePersistableUriPermission(Uri.parse((call.arguments as Map<*, *>)["uri"] as String), Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
                    } catch (_: Exception) {}
                    result.success(null)
                } else if (call.method == "describe") {
                    val tree = Uri.parse((call.arguments as Map<*, *>)["uri"] as String)
                    runFolder(result) { describe(tree) }
                } else if (call.method == "open") {
                    val tree = Uri.parse((call.arguments as Map<*, *>)["uri"] as String)
                    runFolder(result, after = { show(it as Uri) }) { openCall(tree) }
                } else if (call.method in listOf("write", "list", "listTimes", "delete", "copyOut", "rename")) {
                    val args = call.arguments as Map<*, *>
                    runFolder(result) { folderCall(call.method, args) }
                } else {
                    result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "bubblelibre/feedback")
            .setMethodCallHandler { call, result ->
                val check = call.arguments == "check"
                val moved = call.arguments == "moved"
                if (call.method == "vibrate") {
                    try {
                        vibrate(if (check) longArrayOf(0, 60, 120, 60) else if (moved) longArrayOf(0, 40, 80, 40, 80, 40) else longArrayOf(0, 60))
                        result.success(null)
                    } catch (e: RuntimeException) {
                        result.error("vibrate", e.message, null)
                    }
                    return@setMethodCallHandler
                }
                if (call.method != "beep") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                try {
                    val tone = ToneGenerator(AudioManager.STREAM_NOTIFICATION, 80) // the notification volume (owner, 2026-12-09); Do Not Disturb silences it
                    tone.startTone(
                        if (check) ToneGenerator.TONE_PROP_BEEP2 else if (moved) ToneGenerator.TONE_PROP_ACK else ToneGenerator.TONE_PROP_BEEP,
                        if (check) 300 else if (moved) 200 else 120,
                    )
                    // Release once the tone has finished so no native tone generator leaks.
                    handler.postDelayed({ tone.release() }, if (check) 500L else if (moved) 400L else 300L)
                    result.success(null)
                } catch (e: RuntimeException) {
                    result.error("beep", e.message, null)
                }
            }
    }
}
