# Beta.5 batch (short design)

Approved by the owner 2026-12-11 ("gawin ang recommendation"). Sources: app issues #20, #21, #19 and the parked minors.

1. **versionCode from the version (#20).** `MAJOR*1_000_000 + MINOR*10_000 + PATCH*100 + (N for -beta.N, 99 stable)`,
   computed by `app/tool/version_code.sh` (refuses beta N > 98, minor/patch > 99). release.sh uses it and builds the APKs with
   `-P force-version-code-ignoring-abi=true`, so the APKs and the AAB carry the same code and a Play update installs over a
   sideloaded APK. Phone test builds use the same script. RELEASING.md: hotfix branches (`hotfix/…` off `main`, PR back,
   patch bump, then `main` into `dev`); step 6 and "Ready for stable" say Google Play only, no APK on the site.
2. **Support card (#21).** The asset becomes the masked card (name under the QR covered; QR payload unchanged). Add the line
   "The only official QR is in the BubbleLibre app and on the website's Support page. We never send it by chat."
   The "check the receiver" line waits for the owner to say which name GCash shows.
3. **Goldens and title (#19).** The test harness renders screens as a stable build (`1.0.0 (1)`) unless a test asks
   otherwise; `quizzes_screen_beta` and `settings_about_beta` goldens keep the beta look. The page title and its BETA pill
   wrap (the pill goes under the title) instead of cutting the title to "Quizz…". The 📱 and ☁️ emoji become the app's own
   line icons (phone, cloud) so they draw everywhere, goldens included. (Claude's call: the icon set is the app's look.)
4. **Minors.** Type answers' Save ignores a second tap while its dialogs are open. A typed Results row with scores hidden and
   no reason no longer reads "Typed. ." to a screen reader. Save now names the folder that was not found.
5. **Play prep.** `docs/play-store.md`: listing text, screenshots to use, Data safety answers, content rating notes and the
   Console steps in order (including "Use a key from Java keystore").
6. **Housekeeping.** Close #11, #14, #15 after checking each is done in the code.
