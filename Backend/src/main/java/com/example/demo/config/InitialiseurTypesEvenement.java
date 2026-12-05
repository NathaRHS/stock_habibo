package com.example.demo.config;

import java.util.Arrays;
import java.util.List;
import java.util.stream.Collectors;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.boot.ApplicationArguments;
import org.springframework.boot.ApplicationRunner;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Component;

import com.example.demo.entity.TypeEvenementUser;

/**
 * Hibernate a cree t_journal_user.type en ENUM MySQL, avec les valeurs connues a ce
 * moment-la, et ddl-auto=update ne le modifie plus. Une action ajoutee ensuite dans
 * TypeEvenementUser ferait echouer l'enregistrement : on complete donc la liste au
 * demarrage. Rejouable : rien n'est fait si toutes les valeurs sont deja presentes.
 */
@Component
public class InitialiseurTypesEvenement implements ApplicationRunner {

    private static final Logger LOG = LoggerFactory.getLogger(InitialiseurTypesEvenement.class);

    private final JdbcTemplate jdbcTemplate;

    public InitialiseurTypesEvenement(JdbcTemplate jdbcTemplate) {
        this.jdbcTemplate = jdbcTemplate;
    }

    @Override
    public void run(ApplicationArguments args) {
        try {
            List<String> types = jdbcTemplate.queryForList(
                    """
                            SELECT COLUMN_TYPE FROM information_schema.COLUMNS
                            WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 't_journal_user' AND COLUMN_NAME = 'type'
                            """,
                    String.class);
            if (types.isEmpty() || !types.get(0).toLowerCase().startsWith("enum(")) {
                return; // colonne absente ou deja en texte libre
            }
            String actuel = types.get(0);
            boolean complet = Arrays.stream(TypeEvenementUser.values())
                    .allMatch(type -> actuel.contains("'" + type.name() + "'"));
            if (complet) {
                return;
            }
            String valeurs = Arrays.stream(TypeEvenementUser.values())
                    .map(type -> "'" + type.name() + "'")
                    .collect(Collectors.joining(","));
            jdbcTemplate.execute("ALTER TABLE t_journal_user MODIFY COLUMN type ENUM(" + valeurs + ") NOT NULL");
            LOG.info("t_journal_user.type : liste des actions mise a jour");
        } catch (RuntimeException exception) {
            LOG.warn("Liste des actions du journal d'activite non mise a jour : {}", exception.getMessage());
        }
    }
}
