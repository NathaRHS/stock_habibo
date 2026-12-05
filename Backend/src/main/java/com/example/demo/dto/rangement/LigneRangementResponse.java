package com.example.demo.dto.rangement;

import java.time.LocalDate;
import java.time.LocalDateTime;

/**
 * Une consigne de rangement : poser tel article, sur tel emplacement, en telle quantite.
 * dateRangement et rangeur sont vides tant que l'operateur n'a pas confirme.
 */
public record LigneRangementResponse(
        Long mouvementId,
        Long articleId,
        String nomArticle,
        String photoArticle,
        Long emplacementId,
        String nomEmplacement,
        String nomRack,
        Integer numeroEtage,
        Integer nombreConditionnements,
        String nomConditionnement,
        Integer quantitePieces,
        LocalDate dlc,
        LocalDate dlv,
        LocalDateTime dateRangement,
        String rangeur) {
}
