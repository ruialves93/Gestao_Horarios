package com.ruibarata.gestao_horarios
import org.junit.Assert.*
import org.junit.Test

class UpdateRulesTest {
    private val source = "https://github.com/ruialves93/Gestao_Horarios/releases/download/v1.0.8/app-release.apk"
    @Test fun onlyOfficialDownloadAllowed() {
        assertTrue(UpdateRules.source(source, "1.0.8"))
        for (url in listOf(source.replace("https:", "http:"), source.replace("github.com", "github.com.evil.example"),
            "$source?redirect=evil", source.replace("ruialves93", "attacker"), source.replace("github.com", "evil@github.com"))) {
            assertFalse(UpdateRules.source(url, "1.0.8"))
        }
    }
    @Test fun redirectsNeverUseHttpOrUntrustedHosts() {
        assertTrue(UpdateRules.redirect("https://release-assets.githubusercontent.com/a?token=example", source))
        assertFalse(UpdateRules.redirect("http://release-assets.githubusercontent.com/a", source))
        assertFalse(UpdateRules.redirect("https://release-assets.githubusercontent.com.evil.example/a", source))
        assertFalse(UpdateRules.redirect("https://github.com/attacker/repo/update.apk", source))
    }
    @Test fun onlyTheSamePinnedSignerAndAnIncreasingBuildCanUpdateData() {
        val signer = setOf(UpdateRules.SIGNER)
        assertTrue(UpdateRules.candidate(UpdateRules.PACKAGE, "1.0.8", "1.0.8", 9, 8, signer, signer))
        assertFalse(UpdateRules.candidate(UpdateRules.PACKAGE, "1.0.8", "1.0.8", 9, 8, signer, signer, true))
        assertFalse(UpdateRules.candidate(UpdateRules.PACKAGE, "1.0.8", "1.0.8", 9, 8, setOf("evil"), signer))
        assertFalse(UpdateRules.candidate(UpdateRules.PACKAGE, "1.0.8", "1.0.8", 7, 8, signer, signer))
        assertFalse(UpdateRules.candidate("other.app", "1.0.8", "1.0.8", 9, 8, signer, signer))
        assertFalse(UpdateRules.candidate(UpdateRules.PACKAGE, "1.0.8", "1.0.9", 9, 8, signer, signer))
        assertFalse(UpdateRules.candidate(UpdateRules.PACKAGE, "1.0.8", "1.0.8", 9, 8, signer, setOf("evil")))
    }
}
