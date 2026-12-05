package com.example.demo.service;

import static org.assertj.core.api.Assertions.assertThat;

import java.util.List;
import java.util.Map;

import org.junit.jupiter.api.Test;

import com.example.demo.projection.ComptageEcartProjection;
import com.example.demo.service.FiabiliteEmplacementService.Fiabilite;
import com.example.demo.service.FiabiliteEmplacementService.Gravite;
import com.example.demo.service.FiabiliteEmplacementService.Reglages;

/** Classement des ecarts et score de fiabilite, avec les reglages par defaut. */
class FiabiliteEmplacementServiceTest {

    // Tolerance 2 %, majeure des 5 %, poids 0,25 / 1, penalite 10, 90 jours, 3 comptages, exclusion a 50 %.
    private static Reglages reglages(boolean exclusionActive) {
        return new Reglages(2, 5, 0.25, 1, 10, 90, 3, exclusionActive, 50);
    }

    private static ComptageEcartProjection comptage(long emplacementId, int comptee, int theorique) {
        return new ComptageEcartProjection() {
            public Long getEmplacementId() {
                return emplacementId;
            }

            public Integer getQuantiteComptee() {
                return comptee;
            }

            public Integer getQuantiteTheorique() {
                return theorique;
            }
        };
    }

    @Test
    void classeLesEcartsSelonLaToleranceEtLeSeuil() {
        Reglages r = reglages(false);
        assertThat(FiabiliteEmplacementService.classer(100, 100, r)).isEqualTo(Gravite.AUCUNE);
        assertThat(FiabiliteEmplacementService.classer(98, 100, r)).isEqualTo(Gravite.AUCUNE);   // 2 %
        assertThat(FiabiliteEmplacementService.classer(96, 100, r)).isEqualTo(Gravite.MINEURE);  // 4 %
        assertThat(FiabiliteEmplacementService.classer(95, 100, r)).isEqualTo(Gravite.MAJEURE);  // 5 %
        assertThat(FiabiliteEmplacementService.classer(130, 100, r)).isEqualTo(Gravite.MAJEURE); // surplus
        assertThat(FiabiliteEmplacementService.classer(4, 0, r)).isEqualTo(Gravite.MAJEURE);     // rien attendu
    }

    @Test
    void retireDesPointsSelonLeNombreEtLaGraviteDesAnomalies() {
        Map<Long, Fiabilite> resultat = FiabiliteEmplacementService.calculer(List.of(
                comptage(1L, 100, 100),
                comptage(1L, 96, 100),   // mineure : 0,25 x 10 = 2,5 points
                comptage(1L, 80, 100),   // majeure : 1 x 10 = 10 points
                comptage(2L, 50, 50)),
                reglages(false));

        Fiabilite emplacement1 = resultat.get(1L);
        assertThat(emplacement1.comptages()).isEqualTo(3);
        assertThat(emplacement1.mineures()).isEqualTo(1);
        assertThat(emplacement1.majeures()).isEqualTo(1);
        assertThat(emplacement1.score()).isEqualTo(87.5);
        assertThat(resultat.get(2L).score()).isEqualTo(100);
    }

    @Test
    void leScoreNeDescendPasSousZero() {
        List<ComptageEcartProjection> comptages = java.util.stream.IntStream.range(0, 15)
                .mapToObj(i -> comptage(1L, 0, 10))
                .toList();
        assertThat(FiabiliteEmplacementService.calculer(comptages, reglages(false)).get(1L).score()).isZero();
    }

    @Test
    void lExclusionDemandeAssezDeComptagesEtUnTauxSuffisant() {
        List<ComptageEcartProjection> deuxEcarts = List.of(comptage(1L, 0, 10), comptage(1L, 0, 10));
        // Seulement 2 comptages : pas assez pour ecarter l'emplacement.
        assertThat(FiabiliteEmplacementService.calculer(deuxEcarts, reglages(true)).get(1L).exclu()).isFalse();

        List<ComptageEcartProjection> troisComptages = List.of(
                comptage(1L, 0, 10), comptage(1L, 0, 10), comptage(1L, 10, 10));
        // 2 ecarts sur 3 = 67 % >= 50 % : ecarte si l'exclusion est active.
        assertThat(FiabiliteEmplacementService.calculer(troisComptages, reglages(true)).get(1L).exclu()).isTrue();
        assertThat(FiabiliteEmplacementService.calculer(troisComptages, reglages(false)).get(1L).exclu()).isFalse();
    }
}
