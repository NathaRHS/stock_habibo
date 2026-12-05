package com.example.demo.service;

import java.sql.Timestamp;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.server.ResponseStatusException;

import com.example.demo.dto.document.DocumentResponse;
import com.example.demo.dto.document.PageDocumentsResponse;

/**
 * Regroupe tous les documents de l'application par utilite.
 *
 * Il n'y a pas de table « document » : chaque categorie est une condition sur
 * les journaux (type, piece jointe, journal d'origine, ecarts). La liste est
 * paginee et ne contient que des liens : les fichiers ne sont lus ou generes
 * qu'a l'ouverture.
 */
@Service
@Transactional(readOnly = true)
public class DocumentService {

    private static final int TAILLE_MAX = 50;

    // Categorie -> condition SQL. Les conditions sont des constantes : jamais de
    // saisie utilisateur dedans (la recherche passe en parametre).
    private enum Categorie {
        PIECE_ENTREE("t.nom_type_mouvement = 'ENTREE' AND j.url_piece_jointe IS NOT NULL AND j.url_piece_jointe <> ''"),
        PIECE_SORTIE("t.nom_type_mouvement = 'SORTIE' AND j.url_piece_jointe IS NOT NULL AND j.url_piece_jointe <> ''"),
        BON_LIVRAISON("t.nom_type_mouvement = 'SORTIE' AND j.url_bon_livraison IS NOT NULL AND j.url_bon_livraison <> ''"),
        BON_COMMANDE("t.nom_type_mouvement = 'SORTIE' AND j.journal_origine_id IS NULL"),
        BON_RESTE("t.nom_type_mouvement = 'SORTIE' AND j.journal_origine_id IS NOT NULL"),
        BON_ECART("t.nom_type_mouvement = 'ENTREE' AND EXISTS (SELECT 1 FROM t_detail_journal d "
                + "WHERE d.journal_mouvement_id = j.id AND d.quantite_conditionnement_attendue IS NOT NULL)"),
        RAPPORT_INVENTAIRE("t.nom_type_mouvement = 'INVENTAIRE'");

        private final String condition;

        Categorie(String condition) {
            this.condition = condition;
        }
    }

    private static final String FROM = """
             FROM t_journal_mouvement j
             JOIN t_type_mouvement_journal t ON t.id = j.type_mouvement_journal_id
             JOIN t_statut_journal_mouvement st ON st.id = j.statut_id
             LEFT JOIN t_societe s ON s.id = j.fournisseur_id
             LEFT JOIN t_journal_mouvement o ON o.id = j.journal_origine_id
            """;

    private final JdbcTemplate jdbcTemplate;

    public DocumentService(JdbcTemplate jdbcTemplate) {
        this.jdbcTemplate = jdbcTemplate;
    }

    // Nombre de documents par categorie, pour le menu de la page.
    public Map<String, Long> compter() {
        Map<String, Long> compteurs = new LinkedHashMap<>();
        for (Categorie categorie : Categorie.values()) {
            Long total = jdbcTemplate.queryForObject(
                    "SELECT COUNT(*)" + FROM + " WHERE " + categorie.condition, Long.class);
            compteurs.put(categorie.name(), total == null ? 0 : total);
        }
        return compteurs;
    }

    public PageDocumentsResponse lister(String nomCategorie, String recherche, int page, int taille) {
        Categorie categorie = convertir(nomCategorie);
        int pageValide = Math.max(page, 0);
        int tailleValide = Math.min(Math.max(taille, 1), TAILLE_MAX);

        StringBuilder where = new StringBuilder(" WHERE ").append(categorie.condition);
        List<Object> parametres = new ArrayList<>();
        if (recherche != null && !recherche.isBlank()) {
            String motif = "%" + recherche.trim().toLowerCase() + "%";
            where.append(" AND (LOWER(j.reference) LIKE ? OR LOWER(COALESCE(j.nom_client, '')) LIKE ?")
                    .append(" OR LOWER(COALESCE(s.nom_societe, '')) LIKE ?)");
            parametres.add(motif);
            parametres.add(motif);
            parametres.add(motif);
        }

        Long total = jdbcTemplate.queryForObject(
                "SELECT COUNT(*)" + FROM + where, Long.class, parametres.toArray());

        String sql = """
                SELECT j.id, j.reference, j.url_piece_jointe, j.url_bon_livraison, j.nom_client, s.nom_societe,
                       st.nom AS statut, o.reference AS reference_origine,
                       (SELECT MIN(h.date_changement) FROM t_historique_journal_mouvement_statut h
                         WHERE h.journal_mouvement_id = j.id) AS date_creation
                """ + FROM + where + " ORDER BY j.id DESC LIMIT ? OFFSET ?";
        List<Object> parametresPage = new ArrayList<>(parametres);
        parametresPage.add(tailleValide);
        parametresPage.add((long) pageValide * tailleValide);

        List<DocumentResponse> documents = jdbcTemplate.query(sql, (ligne, numero) -> {
            Long journalId = ligne.getLong("id");
            String reference = ligne.getString("reference");
            String client = ligne.getString("nom_client");
            String fournisseur = ligne.getString("nom_societe");
            Timestamp date = ligne.getTimestamp("date_creation");
            String fichierJoint = categorie == Categorie.BON_LIVRAISON
                    ? ligne.getString("url_bon_livraison")
                    : ligne.getString("url_piece_jointe");
            String[] lienEtNom = lienEtNom(categorie, journalId, reference, fichierJoint);

            return new DocumentResponse(
                    categorie.name(),
                    journalId,
                    reference,
                    fournisseur != null ? fournisseur : client,
                    ligne.getString("statut"),
                    date == null ? null : date.toLocalDateTime(),
                    ligne.getString("reference_origine"),
                    lienEtNom[0],
                    lienEtNom[1]);
        }, parametresPage.toArray());

        long totalValide = total == null ? 0 : total;
        boolean suivante = (long) (pageValide + 1) * tailleValide < totalValide;
        return new PageDocumentsResponse(documents, pageValide, tailleValide, totalValide, suivante);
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
