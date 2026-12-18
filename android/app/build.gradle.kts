import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

val admobSecretsFile = rootProject.file("../admob_secrets.json")
val admobAppIdFromSecrets: String? = if (admobSecretsFile.exists()) {
    Regex("\"ADMOB_APP_ID\"\\s*:\\s*\"([^\"]+)\"")
        .find(admobSecretsFile.readText())
        ?.groupValues?.getOrNull(1)
        ?.takeIf { it.isNotBlank() }
} else null
val resolvedReleaseAdmobAppId: String =
    project.findProperty("ADMOB_APP_ID")?.toString()?.takeIf { it.isNotBlank() }
        ?: System.getenv("ADMOB_APP_ID")?.takeIf { it.isNotBlank() }
        ?: admobAppIdFromSecrets
        ?: "ca-app-pub-3940256099942544~3347511713"

android {
    namespace = "com.mynamaz.scheduler"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = "28.2.13676358"

    packaging {
        resources {
            excludes += "/META-INF/{AL2.0,LGPL2.1}"
        }
    }

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    signingConfigs {
        create("release") {
            keyAlias = keystoreProperties.getProperty("keyAlias")
            keyPassword = keystoreProperties.getProperty("keyPassword")
            storeFile = keystoreProperties.getProperty("storeFile")?.let { file(it) }
            storePassword = keystoreProperties.getProperty("storePassword")
        }
    }

    defaultConfig {
        applicationId = "com.mynamaz.scheduler"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        multiDexEnabled = true
        manifestPlaceholders["admobAppId"] = resolvedReleaseAdmobAppId
        manifestPlaceholders["appLabel"] = "My Namaz"
    }

    buildTypes {
        debug {
            versionNameSuffix = "-debug"
            manifestPlaceholders["appLabel"] = "My Namaz"
            manifestPlaceholders["admobAppId"] =
                "ca-app-pub-3940256099942544~3347511713"
        }
        release {
            manifestPlaceholders["appLabel"] = "My Namaz"
            manifestPlaceholders["admobAppId"] = resolvedReleaseAdmobAppId
            proguardFiles("proguard-rules.pro")
            signingConfig = if (keystorePropertiesFile.exists()) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.0.4")
}

flutter {
    source = "../.."
}

dependencies {
    implementation("com.google.android.play:app-update:2.1.0")
}
