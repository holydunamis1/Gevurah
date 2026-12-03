# R8 keep rules for the release build. Each block says why it is there.

# The ads library starts androidx.work at launch and Room builds WorkDatabase_Impl by
# name. Without these the app crashed on open (found on the emulator smoke test).
-keep class androidx.work.** { *; }
-keep class * extends androidx.room.RoomDatabase { *; }
-keep class androidx.room.** { *; }

# flutter_local_notifications stores scheduled notifications with Gson and reads the
# generic types back by reflection; stripped signatures break the daily reminder.
-keepattributes Signature, InnerClasses, EnclosingMethod, *Annotation*
-keep class com.dexterous.** { *; }
-keep class com.google.gson.reflect.TypeToken { *; }
-keep class * extends com.google.gson.reflect.TypeToken

# Flutter references Play Core classes for deferred components that this app does not use.
-dontwarn com.google.android.play.core.**
