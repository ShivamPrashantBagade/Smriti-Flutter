plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "app.smriti"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // Its own id, so it installs beside the Kotlin SMRITI (app.smriti) and never replaces it or its data.
        applicationId = "app.smriti.flutter"
        minSdk = 26   // Android 8.0
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // CI secrets win (see README › Signing). Otherwise the public test key signs the build, so each new test APK
    // installs over the last one. The test key is in a public repo: never publish an APK signed with it.
    signingConfigs {
        create("smriti") {
            val own = System.getenv("SMRITI_KEYSTORE_FILE")?.takeIf { it.isNotBlank() }
            storeFile = file(own ?: "test-only.keystore")
            storePassword = if (own != null) System.getenv("SMRITI_KEYSTORE_PASSWORD") else "smriti-test"
            keyAlias = if (own != null) System.getenv("SMRITI_KEY_ALIAS") else "smriti-test"
            keyPassword = if (own != null) System.getenv("SMRITI_KEY_PASSWORD")?.takeIf { it.isNotBlank() } ?: System.getenv("SMRITI_KEYSTORE_PASSWORD") else "smriti-test"
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("smriti")
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }
    }

    androidResources { noCompress += "wav" }

    // A call that an older Android does not have stops the build instead of the app.
    lint {
        checkOnly += "NewApi"
        fatal += "NewApi"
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
    implementation("androidx.core:core-ktx:1.16.0")
    implementation("androidx.webkit:webkit:1.14.0")
    implementation("androidx.media3:media3-exoplayer:1.8.0")
}
