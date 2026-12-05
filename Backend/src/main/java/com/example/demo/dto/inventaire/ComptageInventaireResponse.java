package com.example.demo.dto.inventaire;

import java.time.LocalDate;
import java.time.LocalDateTime;

public record ComptageInventaireResponse(
        Long comptageInventaireId,
        Long detailJournalId,
        Long articleId,
        String nomArticle,
        String user,
        Long emplacementId,
        String nomEmplacement,
        Integer quantiteComptee,
        Integer ecart,
        LocalDateTime dateComptage,
        LocalDate dlc,
        LocalDate dlv) {
}
