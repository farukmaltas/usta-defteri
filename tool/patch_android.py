"""flutter create ile üretilen android/ klasörüne uygulamanın ihtiyaç duyduğu ayarları ekler.
CI'da her derlemede çalışır; birden fazla çalıştırılması zararsızdır."""
import pathlib
import re

root = pathlib.Path(__file__).resolve().parent.parent / "android"
manifest = root / "app/src/main/AndroidManifest.xml"
m = manifest.read_text()

m = m.replace('android:label="usta_defteri"', 'android:label="Usta Defteri"')

perms = [
    "android.permission.POST_NOTIFICATIONS",
    "android.permission.RECEIVE_BOOT_COMPLETED",
    "android.permission.VIBRATE",
    "android.permission.RECORD_AUDIO",
    "android.permission.USE_BIOMETRIC",
    "android.permission.INTERNET",
]
for p in perms:
    if p not in m:
        m = m.replace("<application", f'<uses-permission android:name="{p}"/>\n    <application', 1)

receivers = """
        <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver" />
        <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver">
            <intent-filter>
                <action android:name="android.intent.action.BOOT_COMPLETED"/>
                <action android:name="android.intent.action.MY_PACKAGE_REPLACED"/>
                <action android:name="android.intent.action.QUICKBOOT_POWERON" />
                <action android:name="com.htc.intent.action.QUICKBOOT_POWERON"/>
            </intent-filter>
        </receiver>
"""
if "ScheduledNotificationReceiver" not in m:
    m = m.replace("</application>", receivers + "    </application>", 1)
# Ses tanıma servisi görünürlüğü (Android 11+)
speech_q = '<intent><action android:name="android.speech.RecognitionService" /></intent>'
if "android.speech.RecognitionService" not in m:
    if "<queries>" in m:
        m = m.replace("<queries>", "<queries>\n        " + speech_q, 1)
    else:
        m = m.replace("</manifest>", "    <queries>\n        " + speech_q + "\n    </queries>\n</manifest>", 1)
manifest.write_text(m)

# Parmak izi (local_auth) FragmentActivity ister
for kt in (root / "app/src/main").rglob("MainActivity.kt"):
    k = kt.read_text()
    k = k.replace("import io.flutter.embedding.android.FlutterActivity", "import io.flutter.embedding.android.FlutterFragmentActivity")
    k = k.replace(": FlutterActivity()", ": FlutterFragmentActivity()")
    kt.write_text(k)

# Eski Android sürümlerinde biyometrik pencere için AppCompat tema
for st in (root / "app/src/main/res").rglob("styles.xml"):
    x = st.read_text()
    x = re.sub(r'parent="@android:style/Theme\.(Light|Black)\.NoTitleBar"', 'parent="Theme.AppCompat.DayNight.NoActionBar"', x)
    st.write_text(x)

kts = root / "app/build.gradle.kts"
groovy = root / "app/build.gradle"
marker = "// usta-defteri-patch"
if kts.exists():
    g = kts.read_text()
    if marker not in g:
        g += f"""
{marker}
android {{
    compileOptions {{
        isCoreLibraryDesugaringEnabled = true
    }}
    lint {{
        checkReleaseBuilds = false
        abortOnError = false
    }}
}}
dependencies {{
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    implementation("androidx.appcompat:appcompat:1.7.0")
}}
"""
        kts.write_text(g)
elif groovy.exists():
    g = groovy.read_text()
    if marker not in g:
        g += f"""
{marker}
android {{
    compileOptions {{
        coreLibraryDesugaringEnabled true
    }}
    lint {{
        checkReleaseBuilds false
        abortOnError false
    }}
}}
dependencies {{
    coreLibraryDesugaring 'com.android.tools:desugar_jdk_libs:2.1.4'
    implementation 'androidx.appcompat:appcompat:1.7.0'
}}
"""
        groovy.write_text(g)
print("android patch tamam")
