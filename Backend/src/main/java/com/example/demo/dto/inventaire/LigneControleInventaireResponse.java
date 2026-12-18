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
                LocalDate dlc, LocalDate dlv, boolean nonCompte,
                String nomConditionnement, Integer piecesParConditionnement) {

        // Une quantite en pieces, ecrite en colis : 26 -> "2 cartons + 2 pièces" (12 par carton).
        public String enColis(long pieces) {
                long total = Math.abs(pieces);
                String signe = pieces < 0 ? "-" : "";
                if (piecesParConditionnement == null || piecesParConditionnement <= 0) {
                        return signe + accorder(total, "pièce");
                }
                long colis = total / piecesParConditionnement;
                long reste = total % piecesParConditionnement;
                String nom = nomConditionnement == null ? "colis" : nomConditionnement.toLowerCase();
                if (reste == 0) {
                        return signe + accorder(colis, nom);
                }
                if (colis == 0) {
                        return signe + accorder(reste, "pièce");
                }
                return signe + accorder(colis, nom) + " + " + accorder(reste, "pièce");
        }

        private static String accorder(long nombre, String nom) {
                boolean pluriel = nombre > 1 && !nom.endsWith("s") && !nom.endsWith("x");
                return nombre + " " + nom + (pluriel ? "s" : "");
        }
}
