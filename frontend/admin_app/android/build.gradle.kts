import java.util.Properties
import com.android.build.api.variant.LibraryAndroidComponentsExtension

allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

val localPropsFile = rootProject.file("local.properties")
val sdkDirPath: String? = if (localPropsFile.exists()) {
    Properties().apply {
        localPropsFile.inputStream().use { load(it) }
    }.getProperty("sdk.dir")
} else {
    null
}

fun resolveInstalledNdk(requested: String?): String? {
    if (sdkDirPath == null) return requested
    if (requested != null && file("$sdkDirPath/ndk/$requested/source.properties").exists()) {
        return requested
    }
    val installedNdks = file("$sdkDirPath/ndk")
        .listFiles()
        ?.filter { it.isDirectory && file("${it.absolutePath}/source.properties").exists() }
        ?.map { it.name }
        ?.sorted()
        .orEmpty()
    return installedNdks.lastOrNull { it.startsWith("28.") }
        ?: installedNdks.lastOrNull()
        ?: requested
}

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
    pluginManager.withPlugin("com.android.library") {
        extensions.findByType(LibraryAndroidComponentsExtension::class.java)?.finalizeDsl { ext ->
            val fallback = resolveInstalledNdk(ext.ndkVersion)
            if (fallback != null && fallback != ext.ndkVersion) {
                ext.ndkVersion = fallback
            }
        }
    }
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
