plugins {
    id("com.android.application")
    id("dev.flutter.flutter-gradle-plugin")
}

dependencies { testImplementation("junit:junit:4.13.2") }

val courierFile = System.getenv("COURIER_KEYSTORE")
val courierPassword = System.getenv("COURIER_KEY_PASSWORD")
val signingReady = !courierFile.isNullOrBlank() && !courierPassword.isNullOrBlank()
android {
    namespace = "com.darmalton.courier"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    defaultConfig {
        applicationId = "com.darmalton.courier"
        minSdk = maxOf(24, flutter.minSdkVersion)
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }
    if (signingReady) {
        signingConfigs {
            create("internalCourier") {
                storeFile = file(requireNotNull(courierFile))
                storePassword = courierPassword
                keyAlias = "courier-internal"
                keyPassword = courierPassword
            }
        }
    }
    buildTypes {
        debug { applicationIdSuffix = ".dev" }
        release {
            if (signingReady) signingConfig = signingConfigs.getByName("internalCourier")
        }
    }
}

tasks.matching { it.name == "preReleaseBuild" }.configureEach {
    doFirst { check(signingReady) { "A dedicated Courier keystore is required" } }
}

kotlin {
    compilerOptions { jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17 }
}
flutter { source = "../.." }
