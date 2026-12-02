## Allow R8 to repackage obfuscated classes into a flat package for smaller DEX & higher obfuscation %
-repackageclasses 'o'

## Flutter wrapper & plugin registrant (other Flutter/Firebase/GMS/Ads rules come from their AAR consumer rules)
-keep class io.flutter.plugins.GeneratedPluginRegistrant { *; }
-dontwarn io.flutter.embedding.**

## Prevent stripping of native JNI methods
-keepclasseswithmembernames class * {
    native <methods>;
}

## Keep runtime annotations & generic signatures needed by Gson/Firestore/Firebase
-keepattributes Signature
-keepattributes *Annotation*
-keepattributes EnclosingMethod
-keepattributes InnerClasses

-dontwarn com.google.firebase.**
-dontwarn com.google.android.gms.**
