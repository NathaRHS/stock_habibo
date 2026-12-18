-- ============================================================================
-- VUE TOTALE : creation de toutes les vues de stock_habibo
-- ============================================================================
-- Regroupe en un seul script les vues de 00_vue_stock.sql et
-- 04_vues_anomalies.sql, plus deux vues anciennes encore presentes en base.
--
-- A charger apres le premier demarrage du backend (Hibernate cree les tables,
-- jamais les vues). Rejouable : CREATE OR REPLACE partout.
-- L'ordre compte : v_ecart_inventaire lit v_mouvement_signe.
--
--   Vue                       Utilisee par le code ?
--   v_stock_par_emplacement   oui (StockRepository, EmplacementRepository)
--   v_mouvement_signe         non : consultation des ecarts en SQL
--   v_ecart_inventaire        non : consultation des ecarts en SQL
--   v_stock_total_article     non : ancienne vue, gardee pour reference
--   v_structure_entrepot      non : ancienne vue, gardee pour reference
--
-- Pas de DEFINER explicite : les vues appartiennent a l'utilisateur qui
-- execute le script.
-- ============================================================================

USE stock_habibo;

-- ----------------------------------------------------------------------------
-- 1. v_stock_par_emplacement : stock physique par article et par emplacement
-- (somme des mouvements signes, hors reserve). Un emplacement vide n'apparait pas.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE VIEW v_stock_par_emplacement AS
SELECT
    conditionnement.article_id,
    mouvement.emplacement_id,
    SUM(mouvement.quantite_pieces_reelle * type_mouvement.sens) AS quantite_stock
FROM t_mouvement_stock mouvement
JOIN t_article_conditionnement conditionnement
    ON conditionnement.id = mouvement.conditionnement_id
JOIN t_type_mouvement type_mouvement
    ON type_mouvement.id = mouvement.type_mouvement_id
WHERE mouvement.en_reserve = FALSE
  AND mouvement.emplacement_id IS NOT NULL
GROUP BY conditionnement.article_id, mouvement.emplacement_id
HAVING SUM(mouvement.quantite_pieces_reelle * type_mouvement.sens) <> 0;

-- ----------------------------------------------------------------------------
-- 2. v_mouvement_signe : un mouvement par ligne, avec sa quantite signee
-- (+ ENTREE / AJUSTEMENT_POSITIF, - SORTIE / AJUSTEMENT_NEGATIF) et son lot
-- (DLC, DLV de la ligne d'entree d'origine). Hors reserve.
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
-- 3. v_ecart_inventaire : un comptage par ligne (un lot dans un emplacement),
-- avec le stock attendu et l'ecart (compte - attendu ; positif = surplus).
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

-- ----------------------------------------------------------------------------
-- 4. v_stock_total_article : stock total par article, tous emplacements.
-- Ancienne vue : elle compte aussi la reserve (pas de filtre en_reserve).
-- ----------------------------------------------------------------------------
CREATE OR REPLACE VIEW v_stock_total_article AS
SELECT
    ac.article_id,
    SUM(ms.quantite_pieces_reelle * tm.sens) AS quantite_stock
FROM t_mouvement_stock ms
JOIN t_article_conditionnement ac ON ac.id = ms.conditionnement_id
JOIN t_type_mouvement          tm ON tm.id = ms.type_mouvement_id
GROUP BY ac.article_id;

-- ----------------------------------------------------------------------------
-- 5. v_structure_entrepot : chaque emplacement avec son rack et son adresse
-- lisible (ex. "RACK-A / Etage 1 / A-001"). Ancienne vue.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE VIEW v_structure_entrepot AS
SELECT
    emplacement.id                AS position_stockage_id,
    rack.id                       AS rack_id,
    rack.nom_rack,
    rack.nombre_etages,
    emplacement.id                AS emplacement_id,
    emplacement.nom_emplacement,
    emplacement.numero_etage,
    CONCAT_WS(' / ',
        rack.nom_rack,
        CONCAT('Etage ', emplacement.numero_etage),
        emplacement.nom_emplacement) AS adresse_stockage
FROM t_emplacement emplacement
JOIN t_rack rack ON rack.id = emplacement.rack_id;

-- ----------------------------------------------------------------------------
-- Controle : les 5 vues doivent apparaitre
-- ----------------------------------------------------------------------------
SELECT TABLE_NAME AS vue_creee
FROM information_schema.VIEWS
WHERE TABLE_SCHEMA = 'stock_habibo'
ORDER BY TABLE_NAME;
