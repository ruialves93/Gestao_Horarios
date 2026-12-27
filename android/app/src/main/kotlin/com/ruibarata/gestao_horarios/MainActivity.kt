package com.ruibarata.gestao_horarios

import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.net.URL
import java.security.MessageDigest
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean
import javax.net.ssl.HttpsURLConnection

/** Official activity and the native trust boundary for APK installation. */
class MainActivity : FlutterFragmentActivity() {
    private val worker = Executors.newSingleThreadExecutor()
    private val updating = AtomicBoolean(false)
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "gestao_horarios/secure_updates")
            .setMethodCallHandler { call, result ->
                if (call.method != "downloadAndInstall") { result.notImplemented(); return@setMethodCallHandler }
                if (!updating.compareAndSet(false, true)) {
                    result.error("BUSY", "Já existe uma atualização em curso.", null)
                    return@setMethodCallHandler
                }
                worker.execute {
                    var completed = false
                    val folder = File(cacheDir, "verified_updates").apply { mkdirs() }
                    val apk = File(folder, "update.apk")
                    try {
                        val version = call.argument<String>("version") ?: error("Versão em falta.")
                        val url = call.argument<String>("url") ?: error("Endereço em falta.")
                        val digest = call.argument<String>("sha256") ?: error("Resumo em falta.")
                        val size = call.argument<Number>("size")?.toLong() ?: 0L
                        require(UpdateRules.source(url, version) && digest.matches(Regex("[a-f0-9]{64}")) &&
                            size in 1..UpdateRules.MAX_BYTES) { "A origem da atualização não é válida." }
                        if (!apk.exists() || apk.length() != size || sha256(apk) != digest) {
                            download(url, apk, size)
                        }
                        require(sha256(apk) == digest) { "A atualização está incompleta ou foi alterada." }
                        verify(apk, version)
                        completed = true
                        runOnUiThread {
                            try {
                                // The Android installer verifies again and asks the user to confirm.
                                if (Build.VERSION.SDK_INT >= 26 && !packageManager.canRequestPackageInstalls()) {
                                    startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                        Uri.parse("package:$packageName")))
                                    result.success("permission_required")
                                } else {
                                    val uri = FileProvider.getUriForFile(this, "$packageName.fileProvider", apk)
                                    startActivity(Intent(Intent.ACTION_VIEW).setDataAndType(uri,
                                        "application/vnd.android.package-archive")
                                        .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION))
                                    result.success("installer_opened")
                                }
                            } catch (_: Exception) {
                                result.error("INSTALLER", "Não foi possível abrir o instalador do Android.", null)
                            } finally { updating.set(false) }
                        }
                    } catch (e: Exception) {
                        apk.delete()
                        runOnUiThread {
                            result.error("UPDATE_REFUSED", e.message ?: "A atualização não pôde ser verificada.", null)
                            updating.set(false)
                        }
                    } finally {
                        if (!completed) apk.delete()
                    }
                }
            }
    }
    private fun sha256(file: File): String {
        val digest = MessageDigest.getInstance("SHA-256")
        file.inputStream().use { input ->
            val buffer = ByteArray(32768)
            while (true) { val n = input.read(buffer); if (n < 0) break; digest.update(buffer, 0, n) }
        }
        return digest.digest().joinToString("") { "%02x".format(it) }
    }
    private fun download(original: String, apk: File, expectedSize: Long) {
        var target = original
        val deadline = System.currentTimeMillis() + 10 * 60 * 1000
        for (hop in 0..4) {
            require(UpdateRules.redirect(target, original)) { "Redirecionamento de atualização recusado." }
            val connection = URL(target).openConnection() as HttpsURLConnection
            try {
                connection.instanceFollowRedirects = false
                connection.connectTimeout = 15000
                connection.readTimeout = 30000
                connection.setRequestProperty("Accept-Encoding", "identity")
                connection.setRequestProperty("User-Agent", "GestaoHorarios-SecureUpdater")
                val status = connection.responseCode
                if (status in setOf(301, 302, 303, 307, 308)) {
                    val location = connection.getHeaderField("Location") ?: error("Endereço de atualização inválido.")
                    target = URL(URL(target), location).toString()
                    continue
                }
                require(status == 200) { "O servidor não disponibilizou a atualização." }
                val declared = connection.contentLengthLong
                require(declared < 0 || declared == expectedSize) { "O tamanho da atualização é inesperado." }
                var total = 0L
                connection.inputStream.use { input -> apk.outputStream().use { output ->
                    val buffer = ByteArray(32768)
                    while (true) {
                        require(System.currentTimeMillis() < deadline) { "O envio da atualização excedeu o tempo permitido." }
                        val n = input.read(buffer); if (n < 0) break
                        total += n
                        require(total <= expectedSize && total <= UpdateRules.MAX_BYTES) { "A atualização excede o tamanho permitido." }
                        output.write(buffer, 0, n)
                    }
                    output.flush()
                } }
                require(total == expectedSize) { "A atualização não ficou completa." }
                return
            } finally { connection.disconnect() }
        }
        error("Demasiados redirecionamentos de atualização.")
    }
    @Suppress("DEPRECATION")
    private fun signatures(info: PackageInfo): Set<String> {
        val certificates = if (Build.VERSION.SDK_INT >= 28) info.signingInfo?.apkContentsSigners else info.signatures
        return certificates?.map { signature ->
            MessageDigest.getInstance("SHA-256").digest(signature.toByteArray()).joinToString("") { "%02x".format(it) }
        }?.toSet() ?: emptySet()
    }
    @Suppress("DEPRECATION")
    private fun verify(apk: File, expectedVersion: String) {
        val flags = if (Build.VERSION.SDK_INT >= 28) PackageManager.GET_SIGNING_CERTIFICATES else PackageManager.GET_SIGNATURES
        // Android collects and verifies the archive certificates (skipVerify=false).
        val candidate = packageManager.getPackageArchiveInfo(apk.absolutePath, flags)
            ?: error("O APK não possui uma assinatura válida.")
        val current = packageManager.getPackageInfo(packageName, flags)
        val code = if (Build.VERSION.SDK_INT >= 28) candidate.longVersionCode else candidate.versionCode.toLong()
        val installed = if (Build.VERSION.SDK_INT >= 28) current.longVersionCode else current.versionCode.toLong()
        require(UpdateRules.candidate(candidate.packageName, candidate.versionName, expectedVersion,
            code, installed, signatures(candidate), signatures(current),
            candidate.applicationInfo?.flags?.and(ApplicationInfo.FLAG_DEBUGGABLE) != 0)) {
            "Atualização recusada: assinatura, aplicação ou versão não corresponde à versão oficial."
        }
    }
}
