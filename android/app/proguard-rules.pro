# Keep Novium's native MethodChannel entrypoint; Flutter plugins and AndroidX/GMS
# libraries ship their own tightly scoped consumer ProGuard rules inside their AARs.
-keep class com.novium.novium_mobile.MainActivity { *; }
-dontwarn com.google.android.play.core.**
-dontwarn javax.annotation.**
-dontwarn org.joda.time.**
-dontwarn error.NonExistentClass
