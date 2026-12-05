package com.example.demo.dto.document;

import java.time.LocalDateTime;

/**
 * Un document de l'application : piece jointe envoyee par un utilisateur, ou
 * PDF genere a la demande. « lien » est le chemin a appeler (avec le jeton)
 * pour recuperer le fichier ; rien n'est charge tant qu'on ne l'ouvre pas.
 */
public record DocumentResponse(
        String categorie,
        Long journalId,
        String reference,
        String tiers,
        String statut,
        LocalDateTime dateCreation,
        String referenceOrigine,
        String lien,
        String nomFichier) {
}
