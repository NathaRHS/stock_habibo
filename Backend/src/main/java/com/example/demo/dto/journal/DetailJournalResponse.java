package com.example.demo.dto.journal;

import java.time.LocalDate;

public record DetailJournalResponse(
         Long id,
        Long articleId,
        String nomArticle,
        Integer quantite,
        Long journalId,
        String reference,
        Integer quantiteConditionnement,
        LocalDate dlc,
        LocalDate dlv,
        // null si aucun ecart n'a ete signale sur ce lot
        Integer quantiteConditionnementAttendue
){
}
