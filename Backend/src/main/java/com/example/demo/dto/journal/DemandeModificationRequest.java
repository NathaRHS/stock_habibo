package com.example.demo.dto.journal;

import java.util.List;

/**
 * Corps de « Modifier » au controle d'une entree : les lots coches en ecart,
 * avec la quantite prevue sur le bon fournisseur (en conditionnements).
 */
public record DemandeModificationRequest(List<EcartLot> ecarts) {

    public record EcartLot(Long detailJournalId, Integer quantiteConditionnementAttendue) {
    }
}
