package com.example.demo.service;

import java.time.LocalDateTime;
import java.util.Collection;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

import org.springframework.stereotype.Service;

import com.example.demo.entity.CleParametreSuggestion;
import com.example.demo.projection.ComptageEcartProjection;
import com.example.demo.repository.ComptageInventaireRepository;

/**
 * Fiabilite d'un emplacement d'apres ses comptages d'inventaire recents.
 *
 * Pour chaque comptage, l'ecart est rapporte au stock attendu (en %) :
 * - jusqu'a la tolerance : pas d'anomalie ;
 * - sous le seuil majeur : anomalie mineure ;
 * - au-dela : anomalie majeure (de meme si rien n'etait attendu mais qu'on a
 * trouve du stock).
 *
 * Score = 100 - penalite x (mineures x poids mineur + majeures x poids majeur),
 * minimum 0.
 * Un emplacement jamais compte garde 100 : on ne le penalise pas faute de
 * donnees.
 */
@Service
public class FiabiliteEmplacementService {

    /** Resultat pour un emplacement. */
    public record Fiabilite(int comptages, int mineures, int majeures, double score, boolean exclu) {

        public int anomalies() {
            return mineures + majeures;
        }
    }

    /** Reglages lus une fois par suggestion. */
    public record Reglages(
            double tolerancePct,
            double seuilMajeurePct,
            double poidsMineure,
            double poidsMajeure,
            double penalitePoints,
            int fenetreJours,
            int minComptages,
            boolean exclusionActive,
            double exclusionTauxPct) {
    }

    static final Fiabilite SANS_COMPTAGE = new Fiabilite(0, 0, 0, 100, false);

    private final ComptageInventaireRepository comptageRepository;
    private final ParametreSuggestionService parametreService;

    public FiabiliteEmplacementService(
            ComptageInventaireRepository comptageRepository,
            ParametreSuggestionService parametreService) {
        this.comptageRepository = comptageRepository;
        this.parametreService = parametreService;
    }

    public Reglages lireReglages() {
        return new Reglages(
                parametreService.valeurDecimale(CleParametreSuggestion.ANOMALIE_TOLERANCE_PCT),
                parametreService.valeurDecimale(CleParametreSuggestion.ANOMALIE_SEUIL_MAJEURE_PCT),
                parametreService.valeurDecimale(CleParametreSuggestion.ANOMALIE_POIDS_MINEURE),
                parametreService.valeurDecimale(CleParametreSuggestion.ANOMALIE_POIDS_MAJEURE),
                parametreService.valeurDecimale(CleParametreSuggestion.ANOMALIE_PENALITE_POINTS),
                (int) parametreService.valeurDecimale(CleParametreSuggestion.ANOMALIE_FENETRE_JOURS),
                (int) parametreService.valeurDecimale(CleParametreSuggestion.ANOMALIE_MIN_COMPTAGES),
                parametreService.valeurDecimale(CleParametreSuggestion.EXCLUSION_ACTIVE) >= 1,
                parametreService.valeurDecimale(CleParametreSuggestion.EXCLUSION_TAUX_PCT));
    }

    /**
     * Fiabilite de chaque emplacement demande, en une seule requete.
     * Un emplacement absent du resultat n'a aucun comptage dans la periode.
     */
    public Map<Long, Fiabilite> evaluer(Collection<Long> emplacementIds, Reglages reglages) {
        if (emplacementIds == null || emplacementIds.isEmpty()) {
            return Map.of();
        }
        LocalDateTime depuis = LocalDateTime.now().minusDays(Math.max(reglages.fenetreJours(), 0));
        List<ComptageEcartProjection> comptages = comptageRepository.trouverComptagesRecents(emplacementIds, depuis);
        return calculer(comptages, reglages);
    }

    /** Partie sans base de donnees, testee a part. */
    static Map<Long, Fiabilite> calculer(List<ComptageEcartProjection> comptages, Reglages reglages) {
        Map<Long, int[]> compteurs = new HashMap<>(); // {comptages, mineures, majeures}
        for (ComptageEcartProjection comptage : comptages) {
            int[] c = compteurs.computeIfAbsent(comptage.getEmplacementId(), id -> new int[3]);
            c[0]++;
            switch (classer(comptage.getQuantiteComptee(), comptage.getQuantiteTheorique(), reglages)) {
                case MINEURE -> c[1]++;
                case MAJEURE -> c[2]++;
                case AUCUNE -> {
                }
            }
        }

        Map<Long, Fiabilite> resultat = new HashMap<>();
        compteurs.forEach((emplacementId, c) -> {
            double anomaliesPonderees = c[1] * reglages.poidsMineure() + c[2] * reglages.poidsMajeure();
            double score = Math.max(0, 100 - reglages.penalitePoints() * anomaliesPonderees);
            double tauxAnomalies = 100.0 * (c[1] + c[2]) / c[0];
            boolean exclu = reglages.exclusionActive()
                    && c[0] >= reglages.minComptages()
                    && tauxAnomalies >= reglages.exclusionTauxPct();
            resultat.put(emplacementId, new Fiabilite(c[0], c[1], c[2], score, exclu));
        });
        return resultat;
    }

    enum Gravite {
        AUCUNE, MINEURE, MAJEURE
    }

    static Gravite classer(Integer quantiteComptee, Integer quantiteTheorique, Reglages reglages) {
        int comptee = quantiteComptee == null ? 0 : quantiteComptee;
        int theorique = quantiteTheorique == null ? 0 : quantiteTheorique;
        int ecart = Math.abs(comptee - theorique);
        if (ecart == 0) {
            return Gravite.AUCUNE;
        }
        if (theorique <= 0) {
            // Rien (ou un stock negatif) attendu : tout ecart est majeur.
            return Gravite.MAJEURE;
        }
        double ecartPct = 100.0 * ecart / theorique;
        if (ecartPct <= reglages.tolerancePct()) {
            return Gravite.AUCUNE;
        }
        return ecartPct < reglages.seuilMajeurePct() ? Gravite.MINEURE : Gravite.MAJEURE;
    }
}
