package com.example.demo.dto.rangement;

import java.util.List;

/** Le rangement d'une entree affectee : ses consignes et leur avancement. */
public record RangementJournalResponse(
        Long journalId,
        String reference,
        String statut,
        int nombreLignes,
        int nombreRangees,
        List<LigneRangementResponse> lignes) {
}
