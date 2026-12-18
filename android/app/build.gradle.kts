import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Firma de release. Las credenciales viven en `android/key.properties`, que NO
// se sube al repositorio (ver .gitignore). Plantilla:
// `android/key.properties.example`.
//
// Sin ese archivo, la build de release FALLA (antes se firmaba en silencio con
// las claves de depuración, y ese artefacto no sirve para Google Play). Para
// probar un release en tu dispositivo sin keystore, pídelo explícitamente:
//   flutter build apk --release --android-project-arg=allowDebugSigning=true
// (firmado con la clave de depuración: NUNCA lo subas a Play).
val keystorePropertiesFile = rootProject.file("key.properties")
val hasReleaseKeystore = keystorePropertiesFile.exists()
val allowDebugSigning =
    (project.findProperty("allowDebugSigning") as String?)?.toBoolean() == true
val keystoreProperties = Properties().apply {
    if (hasReleaseKeystore) {
        load(FileInputStream(keystorePropertiesFile))
    }
}

android {
    namespace = "com.iron_coding.runforwin"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // Identificador definitivo en Google Play: NO se puede cambiar una vez
        // publicada la app.
        applicationId = "com.iron_coding.runforwin"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // versionCode / versionName salen de `version:` en pubspec.yaml
        // (1.0.0+1 → versionName "1.0.0", versionCode 1). Sube el número que va
        // tras el "+" en cada envío a Play.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasReleaseKeystore) {
            create("release") {
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
                storeFile = file(keystoreProperties["storeFile"] as String)
                storePassword = keystoreProperties["storePassword"] as String
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (hasReleaseKeystore) {
                signingConfigs.getByName("release")
            } else {
                // Solo se llega a empaquetar así con -PallowDebugSigning=true
                // (ver la comprobación de abajo).
                signingConfigs.getByName("debug")
            }
        }
    }
}

// Comprobación de firma: si se va a empaquetar un release (APK o AAB) sin
// `key.properties` y sin pedir explícitamente la firma de depuración, se
// detiene la build con instrucciones en lugar de producir un artefacto que
// Google Play rechazaría.
gradle.taskGraph.whenReady {
    val packagesRelease = allTasks.any { task ->
        task.project == project &&
            (task.name == "assembleRelease" || task.name == "bundleRelease")
    }
    if (packagesRelease && !hasReleaseKeystore && !allowDebugSigning) {
        throw GradleException(
            "Falta android/key.properties: la build de release necesita la " +
                "clave de subida (ver android/key.properties.example y el README). " +
                "Para probar en local firmando con la clave de depuración, añade " +
                "--android-project-arg=allowDebugSigning=true (NO sirve para Play)."
        )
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
