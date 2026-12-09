package com.example.demo.dto.inventaire;

import java.time.LocalDate;

/**
 * Une ligne de controle : un lot (article + DLC + DLV) dans un emplacement.
 * dlc et dlv sont vides pour les comptages anciens (faits par article).
 * nonCompte = lot attendu dans un emplacement inventorie, mais jamais scanne :
 * il compte pour 0 (ecart = - stock attendu).
 */
public record LigneControleInventaireResponse(Long EmplacementId, String nomEmplacement, String nomRack,
                Integer numeroEtage, Long ArticleId, String nomArticle, Integer quantiteTheorique,
                Integer quanantiteComptee,
                Long ecart, String user, Long userId, String imageUser,
                LocalDate dlc, LocalDate dlv, boolean nonCompte) {
}
