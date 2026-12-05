-- ============================================================================
-- 04 - VUES D'ANALYSE DES ANOMALIES D'INVENTAIRE
-- ============================================================================
-- A charger apres le premier demarrage du backend (les tables doivent exister).
-- Rejouable : CREATE OR REPLACE.
--
-- Ces vues servent a consulter les ecarts en SQL. Le backend ne les lit pas :
-- la fiabilite des emplacements (OptimisationService) refait le meme calcul
-- directement sur les tables, pour fonctionner meme si ce script n'a pas ete joue.
--
-- Pas de DEFINER explicite : la vue appartient a l'utilisateur qui execute
-- le script, ce qui evite toute dependance a un compte MySQL precis.
-- ============================================================================

USE stock_habibo;

-- ----------------------------------------------------------------------------
-- v_mouvement_signe : un mouvement de stock par ligne, avec sa quantite signee
-- (+ pour une entree ou un AJUSTEMENT_POSITIF, - pour une sortie ou un
-- AJUSTEMENT_NEGATIF). Le lot (DLC, DLV) est celui de la ligne d'entree
-- d'origine (detail_journal_id). La reserve n'est pas du stock physique.
-- La somme de quantite_signee par emplacement redonne v_stock_par_emplacement.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE VIEW v_mouvement_signe AS
SELECT
    m.id,
    m.date_mouvement,
    m.emplacement_id,
    e.nom_emplacement,
    r.nom_rack,
    e.numero_etage,
    a.id                                   AS article_id,
    a.nom_article,
    d.dlc,
    d.dlv,
    tm.nom_type_mouvement,
    m.quantite_pieces_reelle * tm.sens     AS quantite_signee
FROM t_mouvement_stock m
JOIN t_type_mouvement          tm ON tm.id = m.type_mouvement_id
JOIN t_article_conditionnement ac ON ac.id = m.conditionnement_id
JOIN t_article                 a  ON a.id  = ac.article_id
JOIN t_emplacement             e  ON e.id  = m.emplacement_id
JOIN t_rack                    r  ON r.id  = e.rack_id
LEFT JOIN t_detail_journal     d  ON d.id  = m.detail_journal_id
WHERE m.en_reserve = FALSE;

-- ----------------------------------------------------------------------------
-- v_ecart_inventaire : un comptage d'inventaire par ligne, c'est-a-dire un lot
-- (article + DLC + DLV) dans un emplacement.
-- quantite_theorique : le stock attendu enregistre au premier scan ; pour un
-- comptage ancien sans cette valeur, la somme des mouvements jusqu'a la date du
-- comptage (par lot si DLC/DLV sont connues, sinon par article).
-- ecart = quantite_comptee - quantite_theorique (positif = surplus).
-- Les lots attendus mais jamais scannes n'ont pas de comptage : ils
-- n'apparaissent pas ici (l'ecran d'inventaire les ajoute, comptes a 0).
-- ----------------------------------------------------------------------------
CREATE OR REPLACE VIEW v_ecart_inventaire AS
SELECT
    x.*,
    x.quantite_comptee - x.quantite_theorique AS ecart
FROM (
    SELECT
        c.id                  AS comptage_id,
        j.id                  AS journal_id,
        j.reference           AS reference_inventaire,
        s.nom                 AS statut_inventaire,
        c.emplacement_id,
        e.nom_emplacement,
        r.nom_rack,
        a.id                  AS article_id,
        a.nom_article,
        c.dlc,
        c.dlv,
        c.date_comptage,
        c.quantite_comptee,
        COALESCE(c.quantite_theorique, (
            SELECT COALESCE(SUM(m.quantite_signee), 0)
            FROM v_mouvement_signe m
            WHERE m.emplacement_id = c.emplacement_id
              AND m.article_id     = a.id
              AND m.date_mouvement <= c.date_comptage
              AND (c.dlc IS NULL OR (m.dlc = c.dlc AND m.dlv = c.dlv))
        ))                    AS quantite_theorique
    FROM t_comptage_inventaire c
    JOIN t_detail_journal           d ON d.id = c.detail_journal_id
    JOIN t_journal_mouvement        j ON j.id = d.journal_mouvement_id
    JOIN t_statut_journal_mouvement s ON s.id = j.statut_id
    JOIN t_article                  a ON a.id = d.article_id
    JOIN t_emplacement              e ON e.id = c.emplacement_id
    JOIN t_rack                     r ON r.id = e.rack_id
) x;

-- Controle : les deux vues doivent exister
SELECT TABLE_NAME AS vue_creee
FROM information_schema.VIEWS
WHERE TABLE_SCHEMA = 'stock_habibo'
  AND TABLE_NAME IN ('v_mouvement_signe', 'v_ecart_inventaire');

-- Exemple : nombre de comptages et d'ecarts par emplacement (sans tolerance)
-- SELECT emplacement_id,
--        COUNT(*)                                     AS nombre_comptages,
--        SUM(quantite_comptee <> quantite_theorique)  AS nombre_anomalies,
--        SUM(quantite_comptee - quantite_theorique)   AS ecart
-- FROM v_ecart_inventaire
-- GROUP BY emplacement_id
-- ORDER BY nombre_comptages DESC;
