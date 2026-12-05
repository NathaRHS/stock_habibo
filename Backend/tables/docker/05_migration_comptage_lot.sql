-- ============================================================================
-- 05 - MIGRATION : COMPTAGE D'INVENTAIRE PAR LOT
-- ============================================================================
-- Le comptage d'inventaire enregistre maintenant la DLC et la DLV du lot.
-- Un comptage est unique par : ligne du journal + emplacement + DLC + DLV.
--
-- Normalement inutile : le backend fait la meme chose a chaque demarrage
-- (config/InitialiseurComptageParLot). Ce script sert a le faire a la main.
-- A lancer apres le demarrage du backend (Hibernate a ajoute dlc et dlv).
-- ============================================================================

USE stock_habibo;

-- 1. La nouvelle contrainte (si Hibernate ne l'a pas deja creee).
--    Elle doit exister avant de retirer l'ancienne : MySQL a besoin d'un index
--    commencant par detail_journal_id pour la cle etrangere.
ALTER TABLE t_comptage_inventaire
    ADD CONSTRAINT uq_comptage_lot_emplacement
    UNIQUE (detail_journal_id, emplacement_id, dlc, dlv);

-- 2. L'ancienne contrainte (une seule ligne par article et par emplacement).
ALTER TABLE t_comptage_inventaire
    DROP INDEX uq_comptage_detail_emplacement;

-- Controle : seule uq_comptage_lot_emplacement doit apparaitre
SHOW INDEX FROM t_comptage_inventaire WHERE Key_name LIKE 'uq_comptage%';
