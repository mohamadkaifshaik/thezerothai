import groovy.json.JsonSlurper
import java.util.Base64
import java.util.Properties

plugins {
    id("com.android.application")
    // START: FlutterFire Configuration
    id("com.google.gms.google-services")
    id("com.google.firebase.crashlytics")
    // END: FlutterFire Configuration
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// android/key.properties is gitignored (see android/.gitignore); never commit it.
val releaseKeyProperties = Properties().apply {
    val file = rootProject.file("key.properties")
    if (file.exists()) {
        file.inputStream().use { load(it) }
    }
}

fun releaseSigningValue(property: String, envVar: String): String? =
    (releaseKeyProperties.getProperty(property) ?: System.getenv(envVar))
        ?.takeIf { it.isNotBlank() }

// The build's --dart-define values, as the Flutter tool passes them: base64, joined with commas.
val dartDefines: Map<String, String> =
    (project.findProperty("dart-defines") as String?).orEmpty()
        .split(",")
        .filter { it.isNotEmpty() }
        .map { String(Base64.getDecoder().decode(it)) }
        .associate { it.substringBefore("=") to it.substringAfter("=", "") }

// Same rule as AppConfig.resolveFirebaseEnv: anything but "prod" is dev (the app itself refuses a typo).
val isProdBuild = dartDefines["FIREBASE_ENV"] == "prod"

// Push and Crashlytics read google-services.json, the Dart side reads FIREBASE_ENV. A build that mixes the two projects would sign in
// to one and register for push in the other.
run {
    val expected = if (isProdBuild) "dzeroth-prod" else "dzeroth-dev"
    val services = JsonSlurper().parse(file("google-services.json")) as Map<*, *>
    val actual = (services["project_info"] as Map<*, *>)["project_id"]
    if (actual != expected) {
        throw GradleException(
            "android/app/google-services.json is for $actual, but this build is for $expected (--dart-define=FIREBASE_ENV). " +
                "For a prod build copy android/google-services.prod.json over it, and restore it afterwards."
        )
    }
}

android {
    namespace = "com.dzeroth.dzeroth"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.dzeroth.dzeroth"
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
        // The one web address whose links open this build (AndroidManifest.xml).
        manifestPlaceholders["appLinkHost"] = if (isProdBuild) "dzeroth.com" else "dzeroth-dev.web.app"
    }

    signingConfigs {
        // Upload key for release builds. Sources, first match wins per field:
        // android/key.properties (gitignored; storeFile, storePassword,
        // keyAlias, keyPassword) then the DZEROTH_UPLOAD_* environment
        // variables. Values are never printed or logged.
        create("release") {
            val storeFileValue = releaseSigningValue("storeFile", "DZEROTH_UPLOAD_STORE_FILE")
            val storePasswordValue = releaseSigningValue("storePassword", "DZEROTH_UPLOAD_STORE_PASSWORD")
            val keyAliasValue = releaseSigningValue("keyAlias", "DZEROTH_UPLOAD_KEY_ALIAS")
            val keyPasswordValue = releaseSigningValue("keyPassword", "DZEROTH_UPLOAD_KEY_PASSWORD")
            if (
                storeFileValue != null && storePasswordValue != null &&
                keyAliasValue != null && keyPasswordValue != null
            ) {
                // Absolute, or relative to android/app (as in Flutter's signing docs).
                storeFile = file(storeFileValue)
                storePassword = storePasswordValue
                keyAlias = keyAliasValue
                keyPassword = keyPasswordValue
            }
        }
    }

    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
            // R8 renames classes, so Crashlytics needs the mapping of each release. The plugin sends it while the bundle is built; CI's
            // trial build turns that off (-PdzerothUploadMapping=false).
            configure<com.google.firebase.crashlytics.buildtools.gradle.CrashlyticsExtension> {
                mappingFileUploadEnabled = project.findProperty("dzerothUploadMapping") != "false"
            }
            val releaseSigning = signingConfigs.getByName("release")
            if (releaseSigning.storeFile != null) {
                signingConfig = releaseSigning
            } else if (project.findProperty("dzerothExternalReleaseSigning") == "true") {
                // Tagged releases sign the AAB on a separate runner holding the upload key.
                signingConfig = null
            } else if (
                project.findProperty("dzerothRequireReleaseSigning") == "true" ||
                // This block also runs for a debug build, which needs no upload key.
                (isProdBuild && gradle.startParameter.taskNames.any { it.contains("Release") })
            ) {
                throw GradleException(
                    "A prod release (or -PdzerothRequireReleaseSigning=true) needs the upload key, and none is " +
                        "configured. Provide android/key.properties (storeFile, storePassword, " +
                        "keyAlias, keyPassword) or set DZEROTH_UPLOAD_STORE_FILE, " +
                        "DZEROTH_UPLOAD_STORE_PASSWORD, DZEROTH_UPLOAD_KEY_ALIAS and " +
                        "DZEROTH_UPLOAD_KEY_PASSWORD. See app/README.md."
                )
            } else {
                logger.warn(
                    "WARNING: no release upload key configured; signing the release build with the " +
                        "DEBUG key. This build cannot be published. See app/README.md."
                )
                signingConfig = signingConfigs.getByName("debug")
            }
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

// Robolectric would download its Android runtime during the tests, outside Gradle's cache and retries. Gradle fetches it instead.
val robolectricRuntime: Configuration by configurations.creating { isTransitive = false }
val robolectricRuntimeDir = tasks.register<Copy>("robolectricRuntimeDir") {
    from(robolectricRuntime)
    into(layout.buildDirectory.dir("robolectric"))
}
tasks.withType<Test>().configureEach {
    dependsOn(robolectricRuntimeDir)
    systemProperty("robolectric.offline", "true")
    systemProperty("robolectric.dependency.dir", layout.buildDirectory.dir("robolectric").get().asFile.path)
}

dependencies {
    val media3Version = "1.9.2"
    implementation("androidx.media3:media3-transformer:$media3Version")
    implementation("androidx.media3:media3-effect:$media3Version")
    constraints {
        // ML Kit's translator (google_mlkit_translation) asks for 3.0.0 of 2016, which can accept a wrong certificate (CVE-2021-0341,
        // CVE-2016-2402). Every call it makes is the same in 4.12.0.
        implementation("com.squareup.okhttp3:okhttp:4.12.0")
    }

    testImplementation("junit:junit:4.13.2")
    testImplementation("org.robolectric:robolectric:4.16.1")
    // The runtime of the SDK the tests name (@Config(sdk = [34])); the i7 belongs to this Robolectric version.
    robolectricRuntime("org.robolectric:android-all-instrumented:14-robolectric-10818077-i7")
}
