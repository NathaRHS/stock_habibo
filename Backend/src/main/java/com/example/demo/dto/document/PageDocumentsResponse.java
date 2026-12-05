package com.example.demo.dto.document;

import java.util.List;

// Une page de documents : l'ecran charge la suite seulement si on la demande.
public record PageDocumentsResponse(
        List<DocumentResponse> documents,
        int page,
        int taille,
        long total,
        boolean suivante) {
}
