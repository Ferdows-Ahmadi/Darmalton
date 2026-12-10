import com.google.gms.googleservices.GoogleServicesPlugin
import java.util.Properties
import java.util.Base64

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val dartDefines = (project.findProperty("dart-defines") as String?).orEmpty()
    .split(",").filter { it.isNotBlank() }
    .map { String(Base64.getDecoder().decode(it), Charsets.UTF_8) }
val customerDemo = "DARMALTON_DEMO=true" in dartDefines
val emulatorReview = "DARMALTON_EMULATOR_REVIEW=true" in dartDefines
if (emulatorReview) {
    require(!customerDemo && "API_BASE_URL=http://127.0.0.1:8000/api/v1" in dartDefines) {
        "Emulator review requires the isolated loopback API."
    }
}
if (customerDemo) {
    require("API_BASE_URL=http://127.0.0.1:8032/api/v1" in dartDefines) {
        "The customer demonstration requires its isolated loopback API."
    }
}
val keystorePropertiesFile = rootProject.file("key.properties")
// An unconfigured workstation builds a usable inbox and reports push unavailable.
// Development and release require their own matching Firebase registrations.
if (!customerDemo && !emulatorReview && (file("google-services.json").exists() || file("src/debug/google-services.json").exists() ||
    file("src/release/google-services.json").exists())) {
    apply(plugin = "com.google.gms.google-services")
    // For example, a workstation may have a registration for the dev app only.
    // The other build type uses the in-app inbox until its own file is supplied.
    extensions.configure<GoogleServicesPlugin.GoogleServicesPluginConfig> {
        missingGoogleServicesStrategy = GoogleServicesPlugin.MissingGoogleServicesStrategy.WARN
    }
}
val keystoreProperties = Properties()
if (keystorePropertiesFile.exists()) {
    keystorePropertiesFile.inputStream().use(keystoreProperties::load)
}

android {
    namespace = "com.darmalton.pharmacy"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = when { emulatorReview -> "com.darmalton.pharmacy.review"; customerDemo -> "com.darmalton.pharmacy.demo"; else -> "com.darmalton.pharmacy" }
        manifestPlaceholders["accountLinkHost"] = (project.findProperty("darmaltonAccountLinkHost") as String?)
            ?: System.getenv("DARMALTON_ACCOUNT_LINK_HOST") ?: "darmalton.invalid"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    if (customerDemo) {
        sourceSets.getByName("release").manifest.srcFile("src/demoRelease/AndroidManifest.xml")
        sourceSets.getByName("release").res.srcDir("src/demoRelease/res")
    }
    if (emulatorReview) {
        sourceSets.getByName("release").manifest.srcFile("src/emulatorReview/AndroidManifest.xml")
        sourceSets.getByName("release").res.srcDir("src/emulatorReview/res")
    }
    if (keystorePropertiesFile.exists()) {
        signingConfigs {
            create("release") {
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
                storeFile = file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
            }
        }
    }

    buildTypes {
        getByName("debug") {
            applicationIdSuffix = ".dev"
            signingConfig = signingConfigs.getByName("debug")
        }
        getByName("release") {
            if (customerDemo || emulatorReview) {
                signingConfig = signingConfigs.getByName("debug")
            } else if (keystorePropertiesFile.exists()) {
                signingConfig = signingConfigs.getByName("release")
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

dependencies {
    implementation(platform("com.google.firebase:firebase-bom:34.19.0"))
    implementation("com.google.firebase:firebase-messaging")
    testImplementation("junit:junit:4.13.2")
}
