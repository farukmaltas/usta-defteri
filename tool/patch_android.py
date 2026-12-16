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
# ML Kit: sadece Latin metin tanıyıcıyı kullanıyoruz; diğer alfabe modülleri pakette yok
proguard = root / "app/proguard-rules.pro"
rules = """
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**
"""
old = proguard.read_text() if proguard.exists() else ""
if "mlkit.vision.text.chinese" not in old:
    proguard.write_text(old + rules)
pg_marker = "// usta-defteri-proguard"
if kts.exists():
    g = kts.read_text()
    if pg_marker not in g:
        g += f"""
{pg_marker}
android {{
    buildTypes {{
        getByName("release") {{
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }}
    }}
}}
"""
        kts.write_text(g)
elif groovy.exists():
    g = groovy.read_text()
    if pg_marker not in g:
        g += f"""
{pg_marker}
android {{
    buildTypes {{
        release {{
            proguardFiles getDefaultProguardFile('proguard-android-optimize.txt'), 'proguard-rules.pro'
        }}
    }}
}}
"""
        groovy.write_text(g)
# Kalıcı imzalama anahtarı (GitHub secret'tan gelirse kullanılır, yoksa debug imzası)
sign_marker = "// usta-defteri-signing"
if kts.exists():
    g = kts.read_text()
    if sign_marker not in g:
        g += f"""
{sign_marker}
val ustaKeystore = file("upload-keystore.jks")
if (ustaKeystore.exists()) {{
    android {{
        signingConfigs {{
            create("usta") {{
                storeFile = ustaKeystore
                storePassword = System.getenv("KEYSTORE_PASSWORD")
                keyAlias = "usta"
                keyPassword = System.getenv("KEYSTORE_PASSWORD")
            }}
        }}
        buildTypes {{
            getByName("release") {{
                signingConfig = signingConfigs.getByName("usta")
            }}
        }}
    }}
}}
"""
        kts.write_text(g)
# Maven Central sık sık 429 (çok fazla istek) veriyor: önce Google'ın aynasını kullan
MIRROR = "https://maven-central.storage-download.googleapis.com/maven2/"
for f in [root / "build.gradle.kts", root / "settings.gradle.kts", root / "build.gradle", root / "settings.gradle"]:
    if not f.exists():
        continue
    t = f.read_text()
    if MIRROR in t:
        continue
    if f.suffix == ".kts":
        t = t.replace("mavenCentral()", f'maven {{ url = uri("{MIRROR}") }}\n        mavenCentral()')
    else:
        t = t.replace("mavenCentral()", f"maven {{ url '{MIRROR}' }}\n        mavenCentral()")
    f.write_text(t)
# Crashlytics: SDK açılışta "build id" kaynağı arar. Bu kaynak normalde Crashlytics Gradle eklentisi
# (google-services.json gerektirir) tarafından eklenir. Eklentiyi kullanmadan, her derlemeye benzersiz
# bir kimlik yazıyoruz; Dart hataları ve çökmeler raporlanır.
import uuid
res_values = root / "app/src/main/res/values"
res_values.mkdir(parents=True, exist_ok=True)
bid = uuid.uuid4().hex
(res_values / "crashlytics_build_id.xml").write_text(
    '<?xml version="1.0" encoding="utf-8"?>\n<resources>\n'
    f'    <string name="com.google.firebase.crashlytics.mapping_file_id" translatable="false">{bid}</string>\n'
    f'    <string name="com.crashlytics.android.build_id" translatable="false">{bid}</string>\n'
    '</resources>\n'
)
print("android patch tamam")
