import com.flutter.gradle.tasks.CopyFlutterJniLibsTask

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.suipai.scene_speak"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.suipai.scene_speak"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 28
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            proguardFiles("proguard-rules.pro")
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

dependencies {
    implementation("com.google.mlkit:language-id:17.0.6")
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

// Flutter stages the runtime before AGP merges JNI libraries. Replace only the
// ARM64 projector in that task's output, keeping all other ABIs and assets.
val visionSource = rootProject.layout.projectDirectory.dir("vision")
val androidSdk = androidComponents.sdkComponents.sdkDirectory
val visionNdk = android.ndkVersion
tasks.withType<CopyFlutterJniLibsTask>().configureEach {
    inputs.dir(visionSource)
    val nativeBuild = layout.buildDirectory.dir("vision/$name")
    val archive = rootProject.layout.buildDirectory.file("vision/upstream.tar.gz")
    doLast {
        val abi = "arm64-v8a"
        val staged = destinationDir.get().file("$abi/libmtmd.so").asFile
        if (!staged.exists()) return@doLast
        val sourceLibs = intermediateDir.get().dir("native_assets/jniLibs/lib/$abi").asFile
        val sdk = androidSdk.get().asFile
        val bin = sdk.resolve("cmake/3.22.1/bin")
        val exe = if (System.getProperty("os.name").startsWith("Windows")) ".exe" else ""
        val cmake = bin.resolve("cmake$exe").absolutePath
        val build = nativeBuild.get().asFile
        fun runCmake(vararg args: String) {
            check(ProcessBuilder(listOf(cmake) + args).inheritIO().start().waitFor() == 0) {
                "Building the ARM64 MiniCPM vision runtime failed"
            }
        }
        runCmake("-S", visionSource.asFile.absolutePath, "-B", build.absolutePath, "-G", "Ninja",
            "-DCMAKE_MAKE_PROGRAM=" + bin.resolve("ninja$exe"),
            "-DCMAKE_TOOLCHAIN_FILE=" + sdk.resolve("ndk/$visionNdk/build/cmake/android.toolchain.cmake"),
            "-DANDROID_ABI=$abi", "-DANDROID_PLATFORM=android-28", "-DANDROID_STL=c++_static",
            "-DCMAKE_BUILD_TYPE=Release", "-DRUNTIME_DIR=$sourceLibs",
            "-DARCHIVE_CACHE=" + archive.get().asFile)
        runCmake("--build", build.absolutePath, "--target", "mtmd", "--parallel", "6")
        build.resolve("mtmd/libmtmd.so").copyTo(staged, overwrite = true)
    }
}
