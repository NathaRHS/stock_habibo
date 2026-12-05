package com.example.demo.dto.inventaire;

import java.time.LocalDate;
import java.util.List;

/** Bilan du reajustement : ce qui a ete corrige, lot par lot. */
public record AjustementInventaireResponse(
        Long journalId,
        String reference,
        int mouvementsCrees,
        List<ResultatLot> lots) {

    /**
     * resultat : AJUSTE (tout l'ecart corrige), PARTIEL (une partie seulement)
     * ou IGNORE (rien, voir raison). applique est signe, comme l'ecart.
     */
    public record ResultatLot(
            Long emplacementId,
            String nomEmplacement,
            Long articleId,
            String nomArticle,
            LocalDate dlc,
            LocalDate dlv,
            long ecart,
            long applique,
            String resultat,
            String raison) {
    }
}
