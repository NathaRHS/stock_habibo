package com.example.demo.service;

import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.server.ResponseStatusException;

import com.example.demo.dto.document.DocumentResponse;
import com.example.demo.dto.document.PageDocumentsResponse;
import com.example.demo.repository.DocumentRepository;
import com.example.demo.repository.DocumentRepository.Categorie;
import com.example.demo.repository.DocumentRepository.LigneDocument;

/**
 * Regroupe tous les documents de l'application par utilite.
 *
 * Les requetes sont dans DocumentRepository. La liste est paginee et ne contient
 * que des liens : les fichiers ne sont lus ou generes qu'a l'ouverture.
 */
@Service
@Transactional(readOnly = true)
public class DocumentService {

    private static final int TAILLE_MAX = 50;

    private final DocumentRepository documentRepository;

    public DocumentService(DocumentRepository documentRepository) {
        this.documentRepository = documentRepository;
    }

    // Nombre de documents par categorie, pour le menu de la page.
    public Map<String, Long> compter() {
        Map<String, Long> compteurs = new LinkedHashMap<>();
        for (Categorie categorie : Categorie.values()) {
            compteurs.put(categorie.name(), documentRepository.compter(categorie, null));
        }
        return compteurs;
    }

    public PageDocumentsResponse lister(String nomCategorie, String recherche, int page, int taille) {
        Categorie categorie = convertir(nomCategorie);
        int pageValide = Math.max(page, 0);
        int tailleValide = Math.min(Math.max(taille, 1), TAILLE_MAX);

        long total = documentRepository.compter(categorie, recherche);
        List<DocumentResponse> documents = documentRepository
                .rechercher(categorie, recherche, tailleValide, (long) pageValide * tailleValide)
                .stream()
                .map(ligne -> versReponse(categorie, ligne))
                .toList();

        boolean suivante = (long) (pageValide + 1) * tailleValide < total;
        return new PageDocumentsResponse(documents, pageValide, tailleValide, total, suivante);
    }

    private DocumentResponse versReponse(Categorie categorie, LigneDocument ligne) {
        String fichierJoint = categorie == Categorie.BON_LIVRAISON
                ? ligne.urlBonLivraison()
                : ligne.urlPieceJointe();
        String[] lienEtNom = lienEtNom(categorie, ligne.journalId(), ligne.reference(), fichierJoint);

        return new DocumentResponse(
                categorie.name(),
                ligne.journalId(),
                ligne.reference(),
                ligne.nomSociete() != null ? ligne.nomSociete() : ligne.nomClient(),
                ligne.statut(),
                ligne.dateCreation(),
                ligne.referenceOrigine(),
                lienEtNom[0],
                lienEtNom[1]);
    }

    // Chemin a appeler pour obtenir le fichier, et nom propose au telechargement.
    private String[] lienEtNom(Categorie categorie, Long journalId, String reference, String fichierJoint) {
        return switch (categorie) {
            case PIECE_ENTREE, PIECE_SORTIE, BON_LIVRAISON -> {
                String nom = nomFichier(fichierJoint);
                yield new String[] { "/uploads/" + nom, nom };
            }
            case BON_COMMANDE -> new String[] {
                    "/journaux-mouvements/" + journalId + "/bon.pdf", "bon-commande-" + reference + ".pdf" };
            case BON_RESTE -> new String[] {
                    "/journaux-mouvements/" + journalId + "/bon.pdf", "bon-reste-" + reference + ".pdf" };
            case BON_ECART -> new String[] {
                    "/journaux-mouvements/" + journalId + "/bon-ecart.pdf", "bon-ecart-" + reference + ".pdf" };
            case RAPPORT_INVENTAIRE -> new String[] {
                    "/inventaire/" + journalId + "/rapport.pdf", "rapport-inventaire-" + reference + ".pdf" };
        };
    }

    // "uploads/abc.pdf" ou "C:\...\abc.pdf" -> "abc.pdf"
    private String nomFichier(String chemin) {
        String normalise = chemin.replace('\\', '/');
        return normalise.substring(normalise.lastIndexOf('/') + 1);
    }

    private Categorie convertir(String nomCategorie) {
        try {
            return Categorie.valueOf(nomCategorie == null ? "" : nomCategorie.trim().toUpperCase());
        } catch (IllegalArgumentException exception) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Catégorie de document inconnue : " + nomCategorie);
        }
    }
}
