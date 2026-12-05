package com.example.demo.dto.inventaire;

import java.time.LocalDate;
import java.util.List;

/**
 * Lots a reajuster. lignes absent (null) : tous les ecarts ; liste vide : aucun
 * (l'inventaire est cloture sans toucher au stock).
 */
public record AjustementInventaireRequest(List<LotAAjuster> lignes) {

    public record LotAAjuster(Long emplacementId, Long articleId, LocalDate dlc, LocalDate dlv) {
    }
}
