package com.ruibarata.gestao_horarios

import java.net.URI

/** Reject untrusted download origins and incompatible update identities. */
object UpdateRules {
    const val REPO = "ruialves93/Gestao_Horarios"
    const val PACKAGE = "com.ruibarata.gestao_horarios"
    const val SIGNER = "91893d1524ca9420ced1037b9beb87660328d05ee32a5deb056dfb49251a0cb9"
    const val MAX_BYTES = 150L * 1024 * 1024
    fun source(url: String, version: String): Boolean {
        if (!version.matches(Regex("[0-9]+\\.[0-9]+\\.[0-9]+"))) return false
        return try {
            val uri = URI(url)
            uri.scheme == "https" && uri.host == "github.com" && uri.port == -1 &&
                uri.userInfo == null && uri.query == null && uri.fragment == null &&
                uri.rawPath == "/$REPO/releases/download/v$version/app-release.apk"
        } catch (_: Exception) { false }
    }
    fun redirect(url: String, original: String): Boolean = try {
        val uri = URI(url)
        uri.scheme == "https" && uri.userInfo == null && uri.fragment == null &&
            (uri.port == -1 || uri.port == 443) &&
            (url == original || uri.host in setOf("release-assets.githubusercontent.com", "objects.githubusercontent.com"))
    } catch (_: Exception) { false }
    fun candidate(pkg: String, version: String?, expected: String, code: Long, installed: Long,
                  signers: Set<String>, currentSigners: Set<String>, debuggable: Boolean = false): Boolean =
        !debuggable && pkg == PACKAGE && version == expected && code > installed &&
            signers == setOf(SIGNER) && currentSigners == setOf(SIGNER)
}
