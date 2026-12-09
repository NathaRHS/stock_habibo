package com.example.demo.service;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;
import java.util.Set;

import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.server.ResponseStatusException;

import com.example.demo.config.InitialiseurTypesAjustement;
import com.example.demo.dto.inventaire.AjustementInventaireRequest;
import com.example.demo.dto.inventaire.AjustementInventaireResponse;
import com.example.demo.dto.inventaire.AjustementInventaireResponse.ResultatLot;
import com.example.demo.dto.inventaire.LigneControleInventaireResponse;
import com.example.demo.entity.ArticleConditionnement;
import com.example.demo.entity.DetailJournal;
import com.example.demo.entity.Emplacement;
import com.example.demo.entity.JournalMouvement;
import com.example.demo.entity.MouvementStock;
import com.example.demo.entity.StatutJournalMouvementCode;
import com.example.demo.entity.TypeMouvementStock;
import com.example.demo.entity.User;
import com.example.demo.projection.LotSourceProjection;
import com.example.demo.repository.ArticleConditionnementRepository;
import com.example.demo.repository.DetailJournalRepository;
import com.example.demo.repository.EmplacementRepository;
import com.example.demo.repository.JournalMouvementRepository;
import com.example.demo.repository.MouvementStockRepository;
import com.example.demo.repository.StockRepository;
import com.example.demo.repository.TypeMouvementStockRepository;
import com.example.demo.repository.UserRepository;

/**
 * Reajustement du stock apres un inventaire valide.
 *
 * Pour chaque lot en ecart (article + DLC + DLV dans un emplacement), on cree
 * un
 * mouvement de la taille de l'ecart, rattache au lot d'entree d'origine :
 * - manque : AJUSTEMENT_NEGATIF, retire des lots d'origine du plus ancien au
 * plus recent ;
 * - surplus : AJUSTEMENT_POSITIF, ajoute au lot d'origine (deja passe par
 * l'emplacement
 * de preference) ; un lot jamais recu est ignore et doit etre regularise par
 * une entree.
 *
 * On part de l'ecart et non de la quantite comptee : les mouvements faits
 * depuis le
 * comptage restent valables. L'inventaire passe ensuite a CLOTURE : un seul
 * reajustement.
 */
@Service
public class AjustementInventaireService {

    static final String AJUSTE = "AJUSTE";
    static final String PARTIEL = "PARTIEL";
    static final String IGNORE = "IGNORE";

    private final JournalMouvementRepository journalRepository;
    private final InventaireService inventaireService;
    private final StockRepository stockRepository;
    private final DetailJournalRepository detailJournalRepository;
    private final EmplacementRepository emplacementRepository;
    private final ArticleConditionnementRepository conditionnementRepository;
    private final TypeMouvementStockRepository typeMouvementRepository;
    private final MouvementStockRepository mouvementRepository;
    private final UserRepository userRepository;
    private final JournalStatutService journalStatutService;

    public AjustementInventaireService(
            JournalMouvementRepository journalRepository,
            InventaireService inventaireService,
            StockRepository stockRepository,
            DetailJournalRepository detailJournalRepository,
            EmplacementRepository emplacementRepository,
            ArticleConditionnementRepository conditionnementRepository,
            TypeMouvementStockRepository typeMouvementRepository,
            MouvementStockRepository mouvementRepository,
            UserRepository userRepository,
            JournalStatutService journalStatutService) {
        this.journalRepository = journalRepository;
        this.inventaireService = inventaireService;
        this.stockRepository = stockRepository;
        this.detailJournalRepository = detailJournalRepository;
        this.emplacementRepository = emplacementRepository;
        this.conditionnementRepository = conditionnementRepository;
        this.typeMouvementRepository = typeMouvementRepository;
        this.mouvementRepository = mouvementRepository;
        this.userRepository = userRepository;
        this.journalStatutService = journalStatutService;
    }

    @Transactional
    public AjustementInventaireResponse ajuster(
            Long journalId, AjustementInventaireRequest request, String matricule) {

        // Verrou : deux clics simultanes ne peuvent pas reajuster deux fois.
        JournalMouvement journal = journalRepository.findByIdForUpdate(journalId)
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, "Inventaire introuvable"));
        if (!"INVENTAIRE".equalsIgnoreCase(journal.getTypeMouvementJournal().getNomTypeMouvement())) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Ce journal n'est pas un inventaire");
        }
        String statut = journal.getStatut().getNom();
        if (StatutJournalMouvementCode.CLOTURE.getNom().equalsIgnoreCase(statut)) {
            throw new ResponseStatusException(HttpStatus.CONFLICT, "Le stock de cet inventaire a deja ete reajuste");
        }
        if (!StatutJournalMouvementCode.VALIDE.getNom().equalsIgnoreCase(statut)) {
            throw new ResponseStatusException(HttpStatus.CONFLICT,
                    "L'inventaire doit etre valide avant de reajuster le stock");
        }

        User user = userRepository.findByMatricule(matricule)
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, "Utilisateur introuvable"));
        TypeMouvementStock typePositif = trouverType(InitialiseurTypesAjustement.AJUSTEMENT_POSITIF);
        TypeMouvementStock typeNegatif = trouverType(InitialiseurTypesAjustement.AJUSTEMENT_NEGATIF);

        Set<String> selection = selection(request);
        LocalDateTime maintenant = LocalDateTime.now();
        String commentaire = "Ajustement inventaire " + journal.getReference();

        List<MouvementStock> mouvements = new ArrayList<>();
        List<ResultatLot> resultats = new ArrayList<>();

        for (LigneControleInventaireResponse ligne : inventaireService.getInventaireLignes(journalId)) {
            long ecart = ligne.ecart() == null ? 0 : ligne.ecart();
            if (ecart == 0) {
                continue;
            }
            if (selection != null && !selection.contains(
                    cle(ligne.EmplacementId(), ligne.ArticleId(), ligne.dlc(), ligne.dlv()))) {
                continue;
            }
            if (ligne.dlc() == null || ligne.dlv() == null) {
                resultats.add(resultat(ligne, ecart, 0, IGNORE,
                        "Comptage ancien, sans DLC ni DLV : le lot est inconnu"));
                continue;
            }

            Emplacement emplacement = emplacementRepository.getReferenceById(ligne.EmplacementId());
            ArticleConditionnement conditionnement = conditionnementRepository
                    .findFirstByArticleIdOrderByIdAsc(ligne.ArticleId())
                    .orElse(null);
            if (conditionnement == null || conditionnement.getQuantitePieceStandard() == null
                    || conditionnement.getQuantitePieceStandard() <= 0) {
                resultats.add(resultat(ligne, ecart, 0, IGNORE, "Aucun conditionnement valide pour cet article"));
                continue;
            }

            if (ecart < 0) {
                // Manque : on retire des lots d'origine, du plus ancien au plus recent.
                long resteARetirer = -ecart;
                for (LotSourceProjection source : stockRepository.trouverLotsSources(
                        ligne.ArticleId(), ligne.EmplacementId(), ligne.dlc(), ligne.dlv())) {
                    if (resteARetirer == 0) {
                        break;
                    }
                    int disponible = source.getQuantite() == null ? 0 : source.getQuantite();
                    int retrait = (int) Math.min(resteARetirer, disponible);
                    if (retrait <= 0) {
                        continue;
                    }
                    mouvements.add(mouvement(typeNegatif, emplacement, user, conditionnement, retrait,
                            maintenant, commentaire,
                            detailJournalRepository.getReferenceById(source.getDetailJournalId())));
                    resteARetirer -= retrait;
                }
                long applique = (-ecart) - resteARetirer;
                if (resteARetirer == 0) {
                    resultats.add(resultat(ligne, ecart, -applique, AJUSTE, null));
                } else {
                    resultats.add(resultat(ligne, ecart, -applique, applique == 0 ? IGNORE : PARTIEL,
                            "Stock insuffisant pour ce lot : il a bouge depuis le comptage ("
                                    + applique + " piece(s) retiree(s) sur " + (-ecart) + ")"));
                }
            } else {
                // Surplus : on ajoute au lot d'origine (meme article, DLC et DLV).
                List<Long> cible = stockRepository.trouverLotCible(
                        ligne.ArticleId(), ligne.EmplacementId(), ligne.dlc(), ligne.dlv());
                if (cible.isEmpty()) {
                    resultats.add(resultat(ligne, ecart, 0, IGNORE,
                            "Lot jamais recu : a regulariser par une entree"));
                    continue;
                }
                mouvements.add(mouvement(typePositif, emplacement, user, conditionnement, Math.toIntExact(ecart),
                        maintenant, commentaire, detailJournalRepository.getReferenceById(cible.get(0))));
                resultats.add(resultat(ligne, ecart, ecart, AJUSTE, null));
            }
        }

        mouvementRepository.saveAll(mouvements);
        journalStatutService.changerStatut(journal, StatutJournalMouvementCode.CLOTURE, user);

        return new AjustementInventaireResponse(journalId, journal.getReference(), mouvements.size(), resultats);
    }

    private TypeMouvementStock trouverType(String nom) {
        return typeMouvementRepository.findByNomTypeMouvement(nom)
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.INTERNAL_SERVER_ERROR,
                        "Le type de mouvement " + nom + " n'est pas configure"));
    }

    // null : tous les lots en ecart ; sinon, seulement ceux coches.
    private static Set<String> selection(AjustementInventaireRequest request) {
        if (request == null || request.lignes() == null) {
            return null;
        }
        Set<String> cles = new HashSet<>();
        for (AjustementInventaireRequest.LotAAjuster lot : request.lignes()) {
            cles.add(cle(lot.emplacementId(), lot.articleId(), lot.dlc(), lot.dlv()));
        }
        return cles;
    }

    static String cle(Long emplacementId, Long articleId, LocalDate dlc, LocalDate dlv) {
        return emplacementId + "|" + articleId + "|" + dlc + "|" + dlv;
    }

    // Les conditionnements sont arrondis au superieur, comme au scan d'une boite
    // incomplete.
    private static MouvementStock mouvement(TypeMouvementStock type, Emplacement emplacement, User user,
            ArticleConditionnement conditionnement, int pieces, LocalDateTime date, String commentaire,
            DetailJournal lot) {
        int parBoite = conditionnement.getQuantitePieceStandard();
        int conditionnements = (pieces + parBoite - 1) / parBoite;
        return new MouvementStock(type, emplacement, user, conditionnements, conditionnement, pieces,
                date, commentaire, lot, false);
    }

    private static ResultatLot resultat(LigneControleInventaireResponse ligne, long ecart, long applique,
            String resultat, String raison) {
        return new ResultatLot(ligne.EmplacementId(), ligne.nomEmplacement(), ligne.ArticleId(),
                ligne.nomArticle(), ligne.dlc(), ligne.dlv(), ecart, applique, resultat, raison);
    }
}
