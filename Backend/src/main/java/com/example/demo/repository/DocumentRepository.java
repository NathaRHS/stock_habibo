package com.example.demo.repository;

import java.sql.Timestamp;
import java.time.LocalDateTime;
import java.util.ArrayList;
import java.util.List;

import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;

/**
 * Requetes de la page Documents.
 *
 * Il n'y a pas de table « document » (donc pas d'entite ni de JpaRepository) :
 * chaque categorie est une condition sur les journaux.
 */
@Repository
public class DocumentRepository {

    // Categorie -> condition SQL. Les conditions sont des constantes : jamais de
    // saisie utilisateur dedans (la recherche passe en parametre).
    public enum Categorie {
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

    // Une ligne du resultat, telle que lue en base.
    public record LigneDocument(
            Long journalId,
            String reference,
            String urlPieceJointe,
            String urlBonLivraison,
            String nomClient,
            String nomSociete,
            String statut,
            String referenceOrigine,
            LocalDateTime dateCreation) {
    }

    private static final String FROM = """
             FROM t_journal_mouvement j
             JOIN t_type_mouvement_journal t ON t.id = j.type_mouvement_journal_id
             JOIN t_statut_journal_mouvement st ON st.id = j.statut_id
             LEFT JOIN t_societe s ON s.id = j.fournisseur_id
             LEFT JOIN t_journal_mouvement o ON o.id = j.journal_origine_id
            """;

    private final JdbcTemplate jdbcTemplate;

    public DocumentRepository(JdbcTemplate jdbcTemplate) {
        this.jdbcTemplate = jdbcTemplate;
    }

    // Nombre de documents d'une categorie ; recherche vide = tous.
    public long compter(Categorie categorie, String recherche) {
        List<Object> parametres = new ArrayList<>();
        String where = construireWhere(categorie, recherche, parametres);
        Long total = jdbcTemplate.queryForObject(
                "SELECT COUNT(*)" + FROM + where, Long.class, parametres.toArray());
        return total == null ? 0 : total;
    }

    // Une page de documents, les journaux les plus recents d'abord.
    public List<LigneDocument> rechercher(Categorie categorie, String recherche, int limite, long decalage) {
        List<Object> parametres = new ArrayList<>();
        String where = construireWhere(categorie, recherche, parametres);
        parametres.add(limite);
        parametres.add(decalage);

        String sql = """
                SELECT j.id, j.reference, j.url_piece_jointe, j.url_bon_livraison, j.nom_client, s.nom_societe,
                       st.nom AS statut, o.reference AS reference_origine,
                       (SELECT MIN(h.date_changement) FROM t_historique_journal_mouvement_statut h
                         WHERE h.journal_mouvement_id = j.id) AS date_creation
                """ + FROM + where + " ORDER BY j.id DESC LIMIT ? OFFSET ?";

        return jdbcTemplate.query(sql, (ligne, numero) -> {
            Timestamp date = ligne.getTimestamp("date_creation");
            return new LigneDocument(
                    ligne.getLong("id"),
                    ligne.getString("reference"),
                    ligne.getString("url_piece_jointe"),
                    ligne.getString("url_bon_livraison"),
                    ligne.getString("nom_client"),
                    ligne.getString("nom_societe"),
                    ligne.getString("statut"),
                    ligne.getString("reference_origine"),
                    date == null ? null : date.toLocalDateTime());
        }, parametres.toArray());
    }

    // Ajoute a "parametres" les valeurs des "?" de la recherche.
    private String construireWhere(Categorie categorie, String recherche, List<Object> parametres) {
        String where = " WHERE " + categorie.condition;
        if (recherche == null || recherche.isBlank()) {
            return where;
        }
        String motif = "%" + recherche.trim().toLowerCase() + "%";
        parametres.add(motif);
        parametres.add(motif);
        parametres.add(motif);
        return where + " AND (LOWER(j.reference) LIKE ? OR LOWER(COALESCE(j.nom_client, '')) LIKE ?"
                + " OR LOWER(COALESCE(s.nom_societe, '')) LIKE ?)";
    }
}
