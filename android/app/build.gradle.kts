plugins {
    id("com.android.application")
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.ruibarata.gestao_horarios"
    compileSdk = 36

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.ruibarata.gestao_horarios"
        minSdk = flutter.minSdkVersion
        targetSdk = 36
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            // Reuse the installed identity, but never generate a replacement key.
            signingConfig = signingConfigs.create("distribution") {
                storeFile = file(System.getenv("GESTAO_KEYSTORE") ?: "${System.getProperty("user.home")}/.android/debug.keystore")
                storePassword = System.getenv("GESTAO_STORE_PASSWORD") ?: "android"
                keyAlias = System.getenv("GESTAO_KEY_ALIAS") ?: "androiddebugkey"
                keyPassword = System.getenv("GESTAO_KEY_PASSWORD") ?: "android"
            }
        }
    }
}

dependencies {
    testImplementation("junit:junit:4.13.2")
}

kotlin {
    compilerOptions {
        jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
    }
}

flutter {
    source = "../.."
}
