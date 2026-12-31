# The live scenes call these from JavaScript.
-keepclassmembers class * { @android.webkit.JavascriptInterface <methods>; }
# Bell, notification and music sounds are found by name.
-keep class app.smriti.R$raw { *; }
