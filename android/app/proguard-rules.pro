# R8 rules for release builds.

# NewPipeExtractor (docs/PROVIDERS.md) runs YouTube's player JavaScript in
# Mozilla Rhino, which loads classes by reflection, and finds its
# "time ago" parsers by name. Keep both, as NewPipe's own app does.
-keep class org.schabi.newpipe.extractor.timeago.patterns.** { *; }
-keep class org.mozilla.javascript.** { *; }
-keep class org.mozilla.classfile.ClassFileWriter

# Rhino and its tools reference desktop Java APIs that Android does not
# have. Those paths are never taken on Android.
-dontwarn java.beans.**
-dontwarn javax.script.**
-dontwarn jdk.dynalink.**
-dontwarn org.mozilla.javascript.tools.**
