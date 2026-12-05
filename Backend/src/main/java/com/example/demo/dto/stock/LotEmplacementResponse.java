package com.example.demo.dto.stock;

import java.time.LocalDate;

/** Un lot present dans un emplacement : proposé à l'opérateur pendant l'inventaire. */
public record LotEmplacementResponse(
        Long articleId,
        String nomArticle,
        LocalDate dlc,
        LocalDate dlv,
        Integer quantite) {
}
