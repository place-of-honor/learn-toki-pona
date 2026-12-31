import org.gradle.api.tasks.Copy

plugins {
    id("com.android.application")
}

val requestedVersionCode = System.getenv("PLAY_VERSION_CODE")
val appVersionCode = when {
    requestedVersionCode == null -> 4
    else -> requestedVersionCode.toIntOrNull()
        ?.takeIf { it in 1..2_100_000_000 }
        ?: error("PLAY_VERSION_CODE must be between 1 and 2100000000")
}
val appVersionName = System.getenv("PLAY_VERSION_NAME") ?: "1.1.0"

val generatedQuizAssets = layout.buildDirectory.dir("generated/quiz-assets")
val syncQuizAssets = tasks.register<Copy>("syncQuizAssets") {
    from(rootProject.file("quizzes.txt"))
    from(rootProject.file("third_party/lua-LICENSE"))
    into(generatedQuizAssets)
}

android {
    namespace = "org.tokipona.drills"
    compileSdk = 36
    ndkVersion = "27.2.12479018"

    defaultConfig {
        applicationId = "org.tokipona.drills"
        minSdk = 26
        targetSdk = 36
        versionCode = appVersionCode
        versionName = appVersionName

        ndk {
            abiFilters += listOf("armeabi-v7a", "arm64-v8a", "x86_64")
        }
    }

    sourceSets {
        getByName("main") {
            manifest.srcFile("src/main/AndroidManifest.xml")
            java.setSrcDirs(emptyList<String>())
            assets.srcDir(generatedQuizAssets)
        }
    }

    externalNativeBuild {
        cmake {
            path = file("src/main/c/CMakeLists.txt")
            version = "3.22.1"
        }
    }

    packaging {
        jniLibs {
            useLegacyPackaging = false
        }
    }
}

tasks.configureEach {
    if (name == "preBuild") {
        dependsOn(syncQuizAssets)
    }
}
