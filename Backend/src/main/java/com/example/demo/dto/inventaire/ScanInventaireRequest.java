package com.example.demo.dto.inventaire;

import java.time.LocalDate;

/** Un comptage d'inventaire : le lot (DLC + DLV) est obligatoire. */
public record ScanInventaireRequest(
        String codeBarres,
        Long emplacementId,
        Long quantite,
        Integer quantiteConditionnement,
        LocalDate dlc,
        LocalDate dlv
) {
}
