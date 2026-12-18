package com.example.demo.Controller;

import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RestController;

import com.example.demo.dto.rangement.LigneRangementResponse;
import com.example.demo.dto.rangement.RangementJournalResponse;
import com.example.demo.service.RangementService;

/** Rangement d'une entree affectee : les consignes, puis « c'est posé ». */
@RestController
public class RangementController {

    private final RangementService rangementService;

    public RangementController(RangementService rangementService) {
        this.rangementService = rangementService;
    }

    @GetMapping("/journaux-mouvements/{journalId}/rangement")
    public RangementJournalResponse rangement(@PathVariable Long journalId) {
        return rangementService.lister(journalId);
    }

    // POST : operateur ou administrateur (SecurityConfig).
    // [ENTREE 7] L'opérateur confirme qu'un produit est rangé à son emplacement.
    @PostMapping("/rangements/{mouvementId}/poser")
    public LigneRangementResponse poser(@PathVariable Long mouvementId, @AuthenticationPrincipal Jwt jwt) {
        return rangementService.poser(mouvementId, jwt.getSubject());
    }
}
