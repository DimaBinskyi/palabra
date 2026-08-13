import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing material, kept out of the repository (`android/.gitignore`
// already ignores `key.properties` and every keystore). Expected shape:
//
//   storeFile=/Users/you/keys/palabra-upload.jks
//   storePassword=...
//   keyAlias=upload
//   keyPassword=...
//
// When the file is absent the release build falls back to the debug key, so a
// fresh clone can still run `flutter build apk --release` — it simply produces
// an artifact Play refuses, which is the correct outcome. What is not
// acceptable is the previous state, where that fallback was the ONLY path and a
// debug-signed build was indistinguishable from a shippable one.
val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties = Properties().apply {
    if (keystorePropertiesFile.exists()) {
        keystorePropertiesFile.inputStream().use { load(it) }
    }
}

android {
    // The Java/Kotlin package the generated R and BuildConfig classes land in.
    // Deliberately still the template value: it is invisible outside the build,
    // and renaming it means moving MainActivity.kt in the same commit. The
    // identity that becomes irreversible on the first store upload is
    // `applicationId` below, and that one is now correct.
    namespace = "com.palabra.palabra"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // Permanent from the first upload on: Play ties the install base, the
        // update chain and every review to this string, and it cannot be
        // changed afterwards without shipping a different app. The template
        // default named a domain nobody owns.
        applicationId = "com.koolzone.palabra"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("release") {
            if (keystorePropertiesFile.exists()) {
                // A relative `storeFile` resolves against `android/app/`; an
                // absolute path outside the repository is the safer habit.
                storeFile = file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (keystorePropertiesFile.exists()) {
                signingConfigs.getByName("release")
            } else {
                logger.warn(
                    "palabra: android/key.properties is missing — signing the release " +
                        "build with the DEBUG key. The result must not be uploaded."
                )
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

flutter {
    source = "../.."
}
