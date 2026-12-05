package com.example.demo.repository;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.Collection;
import java.util.List;
import java.util.Optional;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import com.example.demo.entity.ComptageInventaire;
import com.example.demo.projection.ComptageEcartProjection;

public interface ComptageInventaireRepository extends JpaRepository<ComptageInventaire, Long> {

    Optional<ComptageInventaire> findByDetailJournalIdAndEmplacementIdAndDlcAndDlv(
            Long detailJournalId,
            Long emplacementId,
            LocalDate dlc,
            LocalDate dlv);

    @Modifying(flushAutomatically = true, clearAutomatically = true)
    @Query(value = """
            INSERT INTO t_comptage_inventaire (
                detail_journal_id,
                emplacement_id,
                dlc,
                dlv,
                quantite_comptee,
                quantite_theorique,
                date_comptage
            )
            VALUES (
                :detailJournalId,
                :emplacementId,
                :dlc,
                :dlv,
                :quantiteComptee,
                :quantiteTheorique,
                :dateComptage
            )
            ON DUPLICATE KEY UPDATE
                quantite_comptee = quantite_comptee + VALUES(quantite_comptee),
                date_comptage = VALUES(date_comptage)
            """, nativeQuery = true)
    // Cle : detail + emplacement + DLC + DLV (un comptage par lot et par emplacement).
    // quantite_theorique n'est dans l'INSERT que : ecrite au premier comptage, jamais modifiee ensuite.
    int ajouterOuIncrementer(
            @Param("detailJournalId") Long detailJournalId,
            @Param("emplacementId") Long emplacementId,
            @Param("dlc") LocalDate dlc,
            @Param("dlv") LocalDate dlv,
            @Param("quantiteComptee") Integer quantiteComptee,
            @Param("quantiteTheorique") Integer quantiteTheorique,
            @Param("dateComptage") LocalDateTime dateComptage);

    List<ComptageInventaire> findAllByDetailJournalJournalMouvementId(
            Long journalId);

    /**
     * Comptages recents des emplacements donnes, pour la fiabilite de la suggestion.
     * Stock attendu : la photo prise au premier scan ; pour un comptage ancien sans
     * photo, la somme des mouvements jusqu'a la date du comptage (meme calcul que la
     * vue v_ecart_inventaire, mais sans dependre d'elle). Les inventaires encore
     * EN COURS sont ignores : leurs comptages ne sont pas termines.
     */
    @Query(value = """
            SELECT
                c.emplacement_id   AS emplacementId,
                c.quantite_comptee AS quantiteComptee,
                COALESCE(c.quantite_theorique, (
                    SELECT COALESCE(SUM(m.quantite_pieces_reelle * tm.sens), 0)
                    FROM t_mouvement_stock m
                    JOIN t_type_mouvement          tm ON tm.id = m.type_mouvement_id
                    JOIN t_article_conditionnement ac ON ac.id = m.conditionnement_id
                    WHERE m.en_reserve = FALSE
                      AND m.emplacement_id = c.emplacement_id
                      AND ac.article_id    = d.article_id
                      AND m.date_mouvement <= c.date_comptage
                ))                 AS quantiteTheorique
            FROM t_comptage_inventaire c
            JOIN t_detail_journal            d ON d.id = c.detail_journal_id
            JOIN t_journal_mouvement         j ON j.id = d.journal_mouvement_id
            JOIN t_statut_journal_mouvement  s ON s.id = j.statut_id
            WHERE c.emplacement_id IN (:emplacementIds)
              AND c.date_comptage >= :depuis
              AND s.nom <> 'EN COURS'
            """, nativeQuery = true)
    List<ComptageEcartProjection> trouverComptagesRecents(
            @Param("emplacementIds") Collection<Long> emplacementIds,
            @Param("depuis") LocalDateTime depuis);
}
