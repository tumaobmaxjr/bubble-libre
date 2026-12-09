import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// The upload key lives outside git (android/key.properties, gitignored). See docs/RELEASING.md.
val keyProps = Properties().apply {
    rootProject.file("key.properties").takeIf { it.exists() }?.inputStream()?.use { load(it) }
}

android {
    namespace = "org.bubblelibre.bubblelibre"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    // the app name comes from resValue (BubbleLibre or BubbleLibre Beta)
    buildFeatures {
        resValues = true
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "org.bubblelibre.bubblelibre"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        // A beta build says so on the home screen (owner, 2026-12-10): decided by the version, never by hand.
        val beta = flutter.versionName.contains("-beta")
        resValue("string", "app_name", if (beta) "BubbleLibre Beta" else "BubbleLibre")
        manifestPlaceholders["appIcon"] = if (beta) "@mipmap/ic_launcher_beta" else "@mipmap/ic_launcher"
    }

    signingConfigs {
        if (keyProps.isNotEmpty()) create("upload") {
            storeFile = file(keyProps.getProperty("storeFile"))
            storePassword = keyProps.getProperty("storePassword")
            keyAlias = keyProps.getProperty("keyAlias")
            keyPassword = keyProps.getProperty("keyPassword")
        }
    }

    buildTypes {
        debug {
            // Its own app: integration_test installs a debug build and must never touch the teacher's app and data.
            applicationIdSuffix = ".debug"
        }
        release {
            // Without key.properties (CI, a fresh clone) it falls back to the debug key: fine to test, refused by Play.
            signingConfig = signingConfigs.findByName("upload") ?: signingConfigs.getByName("debug")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
