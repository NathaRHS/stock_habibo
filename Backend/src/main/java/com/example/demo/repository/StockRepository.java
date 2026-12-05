package com.example.demo.repository;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.List;

import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.Repository;
import org.springframework.data.repository.query.Param;

import com.example.demo.entity.Article;
import com.example.demo.projection.LotEmplacementProjection;
import com.example.demo.projection.LotSourceProjection;
import com.example.demo.projection.StockParEmplacementProjection;
import com.example.demo.projection.StockProjection;
import com.example.demo.projection.TotalMouvementProjection;

public interface StockRepository extends Repository<Article, Long> {

    @Query(value = """
            SELECT
                article_id AS articleId,
                emplacement_id AS emplacementId,
                quantite_stock AS quantiteStock
            FROM v_stock_par_emplacement
            ORDER BY article_id, emplacement_id
            """, nativeQuery = true)
    List<StockParEmplacementProjection> findAllStocksParEmplacement();

    @Query(value = """
            SELECT
                article_id AS articleId,
                emplacement_id AS emplacementId,
                quantite_stock AS quantiteStock
            FROM v_stock_par_emplacement
            WHERE article_id = :articleId
            ORDER BY emplacement_id
            """, nativeQuery = true)
    List<StockParEmplacementProjection> findStocksParEmplacementByArticleId(@Param("articleId") Long articleId);

    @Query(value = """
            SELECT
                conditionnement.article_id AS articleId,
                mouvement.emplacement_id AS emplacementId,
                SUM(mouvement.quantite_pieces_reelle * type_mouvement.sens)
                    AS quantiteStock,
                detail.dlc AS dlc,
                detail.dlv AS dlv,
                MIN(mouvement.date_mouvement) AS dateMouvement
            FROM t_mouvement_stock mouvement
            JOIN t_article_conditionnement conditionnement
                ON conditionnement.id = mouvement.conditionnement_id
            JOIN t_type_mouvement type_mouvement
                ON type_mouvement.id = mouvement.type_mouvement_id
            JOIN t_detail_journal detail
                ON detail.id = mouvement.detail_journal_id
            WHERE conditionnement.article_id = :articleId
              AND mouvement.en_reserve = FALSE
              AND mouvement.emplacement_id IS NOT NULL
            GROUP BY
                detail.id,
                conditionnement.article_id,
                mouvement.emplacement_id,
                detail.dlc,
                detail.dlv
            HAVING SUM(mouvement.quantite_pieces_reelle * type_mouvement.sens) > 0
            ORDER BY
                detail.dlc IS NULL,
                detail.dlc ASC,
                detail.dlv ASC,
                MIN(mouvement.date_mouvement) ASC,
                mouvement.emplacement_id ASC
            """, nativeQuery = true)
    List<StockProjection> findBestArticle(@Param("articleId") Long articleId);

    // Par nom et non par sens : un ajustement d'inventaire n'est ni une entree ni une sortie.
    @Query(value = """
                            SELECT
                SUM(CASE WHEN `type`.nom_type_mouvement = 'ENTREE'
                    THEN mouvement.quantite_pieces_reelle ELSE 0 END) AS totalEntrees,
                SUM(CASE WHEN `type`.nom_type_mouvement = 'SORTIE'
                    THEN mouvement.quantite_pieces_reelle ELSE 0 END) AS totalSorties
            FROM t_mouvement_stock AS mouvement
            JOIN t_type_mouvement AS `type`
                ON `type`.id = mouvement.type_mouvement_id
              JOIN t_detail_journal detail on detail.id = mouvement.detail_journal_id
              JOIN t_article  article on detail.article_id = article.id
              where article.id = :articleId
            group by article.id;
                        """, nativeQuery = true)
    TotalMouvementProjection findTotalEntreeEtSortie(@Param("articleId") Long articleId);

    /*
     * SELECT
     * article_id AS articleId,
     * emplacement_id AS emplacementId,
     * quantite_stock AS quantiteStock,
     * detail.dlc
     * FROM v_stock_par_emplacement
     * JOIN t_detail_journal detail ON detail.article_id = articleId
     * WHERE article_id = :articleId
     * ORDER BY emplacement_id , detail.dlc ASC
     * 
     * 
     * 
     * //test
     * 
     * 
     * SELECT
     * vs.article_id AS articleId,
     * vs.emplacement_id AS emplacementId,
     * vs.quantite_stock AS quantiteStock,
     * detail.dlc,
     * mouvement.date_mouvement
     * FROM v_stock_par_emplacement vs
     * JOIN t_mouvement_stock mouvement
     * ON mouvement.emplacement_id = vs.emplacement_id
     * JOIN t_detail_journal detail
     * ON detail.id = mouvement.detail_journal_id
     * AND detail.article_id = vs.article_id
     * WHERE vs.article_id = :articleId
     * AND detail.dlc IS NOT NULL
     * ORDER BY
     * detail.dlc ASC,
     * mouvement.date_mouvement ASC,
     * vs.emplacement_id ASC
     * 
     * 
     * SELECT
     * vs.article_id AS articleId,
     * vs.emplacement_id AS emplacementId,
     * vs.quantite_stock AS quantiteStock,
     * detail.dlc,
     * mouvement.date_mouvement
     * FROM v_stock_par_emplacement vs
     * JOIN t_mouvement_stock mouvement
     * ON mouvement.emplacement_id = vs.emplacement_id
     * JOIN t_detail_journal detail
     * ON detail.id = mouvement.detail_journal_id
     * AND detail.article_id = vs.article_id
     * WHERE vs.article_id = 1
     * AND detail.dlc IS NOT NULL
     * ORDER BY
     * mouvement.date_mouvement ASC,
     * detail.dlc ASC,
     * vs.emplacement_id ASC
     */

    @Query(value = """
            SELECT COALESCE(MAX(quantite_stock), 0)
            FROM v_stock_par_emplacement
            WHERE article_id = :articleId
              AND emplacement_id = :emplacementId
            """, nativeQuery = true)
    Integer trouverQuantiteTheorique(
            @Param("articleId") Long articleId,
            @Param("emplacementId") Long emplacementId);


    /**
     * Lots presents dans un emplacement a une date : un lot = article + DLC + DLV
     * (deux receptions aux memes dates forment un seul lot sur le terrain).
     * La reserve est exclue, comme dans v_stock_par_emplacement.
     */
    @Query(value = """
            SELECT
                conditionnement.article_id AS articleId,
                article.nom_article AS nomArticle,
                detail.dlc AS dlc,
                detail.dlv AS dlv,
                CAST(SUM(mouvement.quantite_pieces_reelle * type_mouvement.sens) AS SIGNED) AS quantite
            FROM t_mouvement_stock mouvement
            JOIN t_type_mouvement type_mouvement
                ON type_mouvement.id = mouvement.type_mouvement_id
            JOIN t_article_conditionnement conditionnement
                ON conditionnement.id = mouvement.conditionnement_id
            JOIN t_article article
                ON article.id = conditionnement.article_id
            JOIN t_detail_journal detail
                ON detail.id = mouvement.detail_journal_id
            WHERE mouvement.en_reserve = FALSE
              AND mouvement.emplacement_id = :emplacementId
              AND mouvement.date_mouvement <= :date
            GROUP BY conditionnement.article_id, article.nom_article, detail.dlc, detail.dlv
            HAVING SUM(mouvement.quantite_pieces_reelle * type_mouvement.sens) > 0
            ORDER BY article.nom_article, detail.dlc, detail.dlv
            """, nativeQuery = true)
    List<LotEmplacementProjection> trouverLotsEmplacement(
            @Param("emplacementId") Long emplacementId,
            @Param("date") LocalDateTime date);

    /** Stock d'un lot (article + DLC + DLV) dans un emplacement, en pieces. */
    @Query(value = """
            SELECT CAST(COALESCE(SUM(mouvement.quantite_pieces_reelle * type_mouvement.sens), 0) AS SIGNED)
            FROM t_mouvement_stock mouvement
            JOIN t_type_mouvement type_mouvement
                ON type_mouvement.id = mouvement.type_mouvement_id
            JOIN t_article_conditionnement conditionnement
                ON conditionnement.id = mouvement.conditionnement_id
            JOIN t_detail_journal detail
                ON detail.id = mouvement.detail_journal_id
            WHERE mouvement.en_reserve = FALSE
              AND mouvement.emplacement_id = :emplacementId
              AND conditionnement.article_id = :articleId
              AND detail.dlc = :dlc
              AND detail.dlv = :dlv
            """, nativeQuery = true)
    Long trouverQuantiteLot(
            @Param("articleId") Long articleId,
            @Param("emplacementId") Long emplacementId,
            @Param("dlc") LocalDate dlc,
            @Param("dlv") LocalDate dlv);

    /**
     * Lots d'origine (lignes de journal d'entree) d'un lot article + DLC + DLV encore
     * en stock dans un emplacement, du plus anciennement recu au plus recent.
     * Sert a retirer un manque d'inventaire lot par lot.
     */
    @Query(value = """
            SELECT
                detail.id AS detailJournalId,
                CAST(SUM(mouvement.quantite_pieces_reelle * type_mouvement.sens) AS SIGNED) AS quantite
            FROM t_mouvement_stock mouvement
            JOIN t_type_mouvement type_mouvement
                ON type_mouvement.id = mouvement.type_mouvement_id
            JOIN t_detail_journal detail
                ON detail.id = mouvement.detail_journal_id
            WHERE mouvement.en_reserve = FALSE
              AND mouvement.emplacement_id = :emplacementId
              AND detail.article_id = :articleId
              AND detail.dlc = :dlc
              AND detail.dlv = :dlv
            GROUP BY detail.id
            HAVING SUM(mouvement.quantite_pieces_reelle * type_mouvement.sens) > 0
            ORDER BY MIN(mouvement.date_mouvement) ASC, detail.id ASC
            """, nativeQuery = true)
    List<LotSourceProjection> trouverLotsSources(
            @Param("articleId") Long articleId,
            @Param("emplacementId") Long emplacementId,
            @Param("dlc") LocalDate dlc,
            @Param("dlv") LocalDate dlv);

    /**
     * Lot d'entree auquel rattacher un surplus d'inventaire : meme article, DLC et DLV.
     * D'abord un lot deja passe par cet emplacement, puis le plus recent.
     * Aucun resultat : ce lot n'a jamais ete recu (surplus a regulariser par une entree).
     */
    @Query(value = """
            SELECT detail.id
            FROM t_detail_journal detail
            JOIN t_journal_mouvement journal
                ON journal.id = detail.journal_mouvement_id
            JOIN t_type_mouvement_journal type_journal
                ON type_journal.id = journal.type_mouvement_journal_id
            WHERE type_journal.nom_type_mouvement = 'ENTREE'
              AND detail.article_id = :articleId
              AND detail.dlc = :dlc
              AND detail.dlv = :dlv
            ORDER BY
                EXISTS (
                    SELECT 1 FROM t_mouvement_stock mouvement
                    WHERE mouvement.detail_journal_id = detail.id
                      AND mouvement.emplacement_id = :emplacementId
                ) DESC,
                detail.id DESC
            LIMIT 1
            """, nativeQuery = true)
    List<Long> trouverLotCible(
            @Param("articleId") Long articleId,
            @Param("emplacementId") Long emplacementId,
            @Param("dlc") LocalDate dlc,
            @Param("dlv") LocalDate dlv);
}
