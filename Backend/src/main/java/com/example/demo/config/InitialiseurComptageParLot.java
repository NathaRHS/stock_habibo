package com.example.demo.config;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.boot.ApplicationArguments;
import org.springframework.boot.ApplicationRunner;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Component;

/**
 * Migration du comptage d'inventaire par lot, rejouee sans risque a chaque demarrage.
 *
 * Hibernate (ddl-auto=update) ajoute les colonnes dlc/dlv et la nouvelle contrainte
 * uq_comptage_lot_emplacement, mais ne supprime jamais l'ancienne
 * uq_comptage_detail_emplacement (detail + emplacement). Tant qu'elle existe, deux
 * lots du meme article dans un emplacement seraient fusionnes : on la retire ici.
 * Meme operation que tables/docker/05_migration_comptage_lot.sql.
 */
@Component
public class InitialiseurComptageParLot implements ApplicationRunner {

    private static final Logger LOG = LoggerFactory.getLogger(InitialiseurComptageParLot.class);
    private static final String TABLE = "t_comptage_inventaire";
    private static final String ANCIENNE = "uq_comptage_detail_emplacement";
    private static final String NOUVELLE = "uq_comptage_lot_emplacement";

    private final JdbcTemplate jdbcTemplate;

    public InitialiseurComptageParLot(JdbcTemplate jdbcTemplate) {
        this.jdbcTemplate = jdbcTemplate;
    }

    @Override
    public void run(ApplicationArguments args) {
        try {
            if (!indexExiste(ANCIENNE)) {
                return;
            }
            // La nouvelle contrainte d'abord : MySQL garde ainsi un index sur
            // detail_journal_id pour sa cle etrangere quand l'ancienne disparait.
            if (!indexExiste(NOUVELLE)) {
                jdbcTemplate.execute("ALTER TABLE " + TABLE + " ADD CONSTRAINT " + NOUVELLE
                        + " UNIQUE (detail_journal_id, emplacement_id, dlc, dlv)");
            }
            jdbcTemplate.execute("ALTER TABLE " + TABLE + " DROP INDEX " + ANCIENNE);
            LOG.info("Comptage d'inventaire : contrainte {} remplacee par {}", ANCIENNE, NOUVELLE);
        } catch (RuntimeException exception) {
            // Base autre que MySQL (tests) ou droits insuffisants : on le signale sans bloquer.
            LOG.warn("Migration du comptage par lot non appliquee : {}", exception.getMessage());
        }
    }

    private boolean indexExiste(String nom) {
        Integer nombre = jdbcTemplate.queryForObject(
                """
                        SELECT COUNT(*) FROM information_schema.STATISTICS
                        WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = ? AND INDEX_NAME = ?
                        """,
                Integer.class, TABLE, nom);
        return nombre != null && nombre > 0;
    }
}
