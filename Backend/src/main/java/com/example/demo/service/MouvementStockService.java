package com.example.demo.service;

import java.time.LocalDate;
import java.time.LocalDateTime;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.Set;

/*
Recuperer la liste Affectations


Affectations[
    {
        idDetailJournal:1
        idEmplacement:1
        Quantite:125
        
        },
        {
        idDetailJournal:1
        idEmplacement:1
        Quantite:12

    },
]
-verifier somme  produit detail == produit dans la base -> LEVER UNE EXCEPTION{tel produit tsy mifanintsy}
-verifier d'abord si le journal a une statut validee
- verifier le detail produit
    - verifier le type conditionnement
        - verifier paletteconfiguration
    -verifier si emplacement choisi ne contient pas d'autres articles ou ne dépasse pas la quantité prévu si il ne contient pas d'autres articles(mettre dans la reserve)

    - faire ça pour toutes les articles 


    -Prendre le detailJournal et ses mouvements
        Si article existe : verifier si même type que dans DetailJournal sinon LEVER EXCEPTION.
        Si vide : insérer.



        /*
1. Récupérer la liste des affectations.

2. Vérifier :
   - requête non vide ;
   - identifiants présents ;
   - quantités positives ;
   - aucune répétition detailJournal + emplacement.

3. Récupérer le journal.
   - vérifier qu’il existe ;
   - vérifier qu’il est VALIDE.

4. Regrouper les affectations par DetailJournal.

5. Pour chaque DetailJournal :
   - vérifier qu’il existe ;
   - vérifier qu’il appartient au journal ;
   - récupérer son Article ;
   - récupérer son unique ArticleConditionnement ;
   - récupérer sa PaletteConditionnement ;
   - additionner les quantités affectées ;
   - vérifier que la somme correspond à
     detailJournal.quantiteConditionnement.

6. Pour chaque affectation
   - récupérer l’Emplacement ;
   - récupérer les mouvements existants de cet emplacement ;
   - calculer son stock net ;

   Si l’emplacement est vide :
       calculer la quantité pouvant entrer.

   Si l’emplacement contient le même Article :
       calculer sa capacité restante.

   Si l’emplacement contient un autre Article :
       ne rien placer dans cet emplacement ;
       envoyer toute la quantité en réserve.

   Si la quantité dépasse la capacité restante :
       placer ce qui rentre ;
       envoyer le surplus en réserve.

7. Construire les MouvementStock normaux et ceux de réserve.

8. Enregistrer tous les mouvements avec saveAll.
*/

import org.springframework.stereotype.Service;
import org.springframework.http.HttpStatus;
import org.springframework.web.server.ResponseStatusException;

import com.example.demo.dto.stock.ActiviteEmplacementResponse;
import com.example.demo.dto.stock.AffectationStockRequest;
import com.example.demo.dto.stock.CreerMouvementsStockRequest;
import com.example.demo.dto.picking.LignePickingResponse;
import com.example.demo.dto.stock.MouvementStockResponse;
import com.example.demo.dto.stock.PeriodeSynthese;
import com.example.demo.dto.stock.PointMensuelResponse;
import com.example.demo.dto.stock.SyntheseMouvementsResponse;
import com.example.demo.entity.Article;
import com.example.demo.entity.ArticleConditionnement;
import com.example.demo.entity.DetailJournal;
import com.example.demo.entity.Emplacement;
import com.example.demo.entity.JournalMouvement;
import com.example.demo.entity.LignePicking;
import com.example.demo.entity.MouvementStock;
import com.example.demo.entity.PaletteConditionnement;
import com.example.demo.entity.Picking;
import com.example.demo.entity.Prelevement;
import com.example.demo.entity.StatutJournalMouvementCode;
import com.example.demo.entity.StatutLignePickingCode;
import com.example.demo.entity.StatutPickingCode;
import com.example.demo.entity.TypeMouvementStock;
import com.example.demo.entity.User;
import com.example.demo.projection.PointMensuelProjection;
import com.example.demo.projection.SynthesePeriodeProjection;
import com.example.demo.repository.DetailJournalRepository;
import com.example.demo.repository.EmplacementRepository;
import com.example.demo.repository.JournalMouvementRepository;
import com.example.demo.repository.MouvementStockRepository;
import com.example.demo.repository.PaletteConditionnementRepository;
import com.example.demo.repository.PickingRepository;
import com.example.demo.repository.PrelevementRepository;
import com.example.demo.repository.TypeMouvementStockRepository;
import com.example.demo.repository.UserRepository;

import jakarta.transaction.Transactional;

@Service
public class MouvementStockService {

    private final JournalMouvementRepository journalMouvementRepository;
    private final PaletteConditionnementRepository palelConditionnementRepository;
    private final DetailJournalRepository detailJournalRepository;
    private final JournalStatutService journalStatutService;
    private final EmplacementRepository emplacementRepository;
    private final MouvementStockRepository mouvementStockRepository;
    private final PickingRepository pickingRepository;
    private final UserRepository userRepository;
    private final PrelevementRepository prelevementRepository;
    private final LignePickingStatutService lignePickingStatutService;
    private final BonResteService bonResteService;

    private final TypeMouvementStockRepository typeMouvementStockRepository;

    private static final String STATUT_VALIDE_JOURNAL = "VALIDE";
    private static final String STATUT_MODIFIE_JOURNAL = "MODIFIE";
    private static final String STATUT_AFFECTE = "AFFECTEE";
    private static final String TYPE_MOUVEMENT_ENTREE = "ENTREE";

    public MouvementStockService(JournalMouvementRepository journalMouvementRepository,
            PickingRepository pickingRepository,
            PrelevementRepository prelevementRepository,
            DetailJournalRepository detailJournalRepository, MouvementStockRepository mouvementStockRepository,
            EmplacementRepository emplacementRepository,
            PaletteConditionnementRepository palelConditionnementRepository,
            UserRepository userRepository,
            JournalStatutService journalStatutService,
            TypeMouvementStockRepository typeMouvementStockRepository,
            LignePickingStatutService lignePickingStatutService,
            BonResteService bonResteService) {
        this.lignePickingStatutService = lignePickingStatutService;
        this.bonResteService = bonResteService;
        this.journalMouvementRepository = journalMouvementRepository;
        this.palelConditionnementRepository = palelConditionnementRepository;
        this.detailJournalRepository = detailJournalRepository;
        this.emplacementRepository = emplacementRepository;
        this.mouvementStockRepository = mouvementStockRepository;
        this.userRepository = userRepository;
        this.typeMouvementStockRepository = typeMouvementStockRepository;
        this.pickingRepository = pickingRepository;
        this.prelevementRepository = prelevementRepository;
        this.journalStatutService = journalStatutService;
    }


    public void checkPiecesRestantes(Map<Long,Integer>piecesRestantesParDetail){
        for (Map.Entry<Long, Integer> entree : piecesRestantesParDetail.entrySet()) {
            if (entree.getValue() != 0) {
                throw new ResponseStatusException(
                        HttpStatus.BAD_REQUEST,
                        "Toutes les pieces du detail " + entree.getKey()
                                + " n'ont pas ete reparties");
            }
        }
    }

    public Map<Long, Integer> verifierSiQuantiteAffecteeVrai(Map<Long, Integer> affectations) {

        for (Map.Entry<Long, Integer> entree : affectations.entrySet()) {
            Long detailJournalId = entree.getKey();
            Integer quantiteAffectee = entree.getValue();

            DetailJournal correspondant = detailJournalRepository.findById(detailJournalId)
                    .orElseThrow(() -> new ResponseStatusException(
                            HttpStatus.NOT_FOUND,
                            "Detail journal introuvable : " + detailJournalId));

            if (!correspondant.getQuantiteConditionnement().equals(quantiteAffectee)) {
                throw new ResponseStatusException(
                        HttpStatus.BAD_REQUEST,
                        "La quantite affectee au detail " + detailJournalId
                                + " ne correspond pas a la quantite attendue");
            }

            // rechercher le DetailJournal
            // comparer quantiteAffectee avec getQuantiteConditionnement()
        }
        return affectations;
    }

    public Map<Long, Integer> regrouperAffectations(
            List<AffectationStockRequest> lignes,
            JournalMouvement journalMouvement) {

        Map<Long, Integer> regroupees = new LinkedHashMap<>();

        for (AffectationStockRequest ligne : lignes) {
            if (ligne == null
                    || ligne.detailJournalId() == null
                    || ligne.emplacementId() == null
                    || ligne.nombreConditionnements() == null
                    || ligne.nombreConditionnements() <= 0) {
                throw new ResponseStatusException(
                        HttpStatus.BAD_REQUEST,
                        "Une affectation est incomplete ou possede une quantite invalide");
            }

            DetailJournal detailJournal = detailJournalRepository.findById(ligne.detailJournalId())
                    .orElseThrow(() -> new ResponseStatusException(
                            HttpStatus.NOT_FOUND,
                            "Detail journal introuvable : " + ligne.detailJournalId()));

            if (detailJournal.getJournalMouvement() == null
                    || !journalMouvement.getId().equals(detailJournal.getJournalMouvement().getId())) {
                throw new ResponseStatusException(
                        HttpStatus.BAD_REQUEST,
                        "Le detail journal " + detailJournal.getId()
                                + " n'appartient pas au journal " + journalMouvement.getId());
            }

            // Si le detail est deja la, on additionne ; sinon on l'ajoute.
            regroupees.merge(ligne.detailJournalId(), ligne.nombreConditionnements(), Integer::sum);
        }

        return regroupees;
    }

    @Transactional
    public List<MouvementStockResponse> creerEntreeStock(Long journalId, CreerMouvementsStockRequest request,
            String matricule) {

        if (request == null || request.affectations() == null || request.affectations().isEmpty()) {
            throw new ResponseStatusException(
                    HttpStatus.BAD_REQUEST,
                    "La liste des affectations fournie est vide");
        }

        List<AffectationStockRequest> listeDesAffectations = request.affectations();
        // verifier si le journal existe

        // Verrous : le journal d'abord, puis les emplacements par identifiant
        // croissant.
        // Ils doivent venir AVANT toute autre lecture : MySQL (REPEATABLE READ) fige sa
        // vue de la base a la premiere lecture simple ; lues apres les verrous, les
        // quantites en stock incluent les mouvements deja valides par un autre admin.
        // - meme journal : la 2e requete attend, voit AFFECTEE et est refusee (409) ;
        // - meme emplacement : la capacite est relue une fois l'autre affectation
        // validee.
        // L'ordre croissant evite que deux requetes s'attendent l'une l'autre.
        JournalMouvement journalMouvement = journalMouvementRepository.findByIdForUpdate(journalId)
                .orElseThrow(() -> new ResponseStatusException(
                        HttpStatus.NOT_FOUND,
                        "Journal introuvable"));
        // Affectable si VALIDE, ou MODIFIE (ecart signale au controle : on range
        // quand meme ce qui est reellement arrive).
        String statutJournal = journalMouvement.getStatut().getNom();
        if (!statutJournal.equals(STATUT_VALIDE_JOURNAL) && !statutJournal.equals(STATUT_MODIFIE_JOURNAL)) {
            throw new ResponseStatusException(
                    HttpStatus.CONFLICT,
                    "Le journal doit être VALIDE ou MODIFIE pour être affecté (statut actuel : "
                            + statutJournal + ")");
        }
        verrouillerEmplacements(listeDesAffectations);

        // Recuperer l'utilisateur qui valide l'entree depuis le matricule du JWT.
        User utilisateur = userRepository.findByMatricule(matricule)
                .orElseThrow(() -> new ResponseStatusException(
                        HttpStatus.UNAUTHORIZED,
                        "Utilisateur authentifie introuvable"));

        // Rechercher le type par son nom et non avec un identifiant fixe.
        TypeMouvementStock typeMouvementEntree = typeMouvementStockRepository
                .findByNomTypeMouvement(TYPE_MOUVEMENT_ENTREE)
                .orElseThrow(() -> new ResponseStatusException(
                        HttpStatus.INTERNAL_SERVER_ERROR,
                        "Le type de mouvement ENTREE n'est pas configure"));

        // regroupement liste affectation
        Map<Long, Integer> affectation = new LinkedHashMap<>();
        affectation = regrouperAffectations(listeDesAffectations, journalMouvement);
        affectation = verifierSiQuantiteAffecteeVrai(affectation);

        // Verifier qu'aucun detail du journal n'a ete oublie dans le JSON et
        // qu'aucune entree n'a deja ete creee pour ce detail.
        for (DetailJournal detailJournal : journalMouvement.getDetails()) {
            if (!affectation.containsKey(detailJournal.getId())) {
                throw new ResponseStatusException(
                        HttpStatus.BAD_REQUEST,
                        "Aucune affectation pour le detail " + detailJournal.getId());
            }
            if (mouvementStockRepository.existsByDetailJournalId(detailJournal.getId())) {
                throw new ResponseStatusException(
                        HttpStatus.CONFLICT,
                        "Des mouvements existent deja pour le detail " + detailJournal.getId());
            }
        }

        // Les mouvements sont construits en memoire et seront enregistres ensemble
        // seulement apres la validation de toutes les affectations.
        List<MouvementStock> mouvementsAPreparer = new ArrayList<>();

        // Conserver les pieces exactes restant a repartir pour chaque detail. Cette
        // map evite de transformer une derniere boite partielle en boite pleine.
        Map<Long, Integer> piecesRestantesParDetail = new LinkedHashMap<>();
        for (DetailJournal detailJournal : journalMouvement.getDetails()) {
            piecesRestantesParDetail.put(detailJournal.getId(), detailJournal.getQuantite());
        }

        // Tenir compte des lignes precedentes du meme JSON lorsqu'elles visent le
        // meme emplacement, meme si elles ne sont pas encore en base.
        Map<Long, Long> quantitesPlanifieesParEmplacement = new LinkedHashMap<>();
        Map<Long, Long> articlePlanifieParEmplacement = new LinkedHashMap<>();
        LocalDateTime dateMouvement = LocalDateTime.now();

        for (AffectationStockRequest affectationTsirairay : listeDesAffectations) {
            Long detailJournalId = affectationTsirairay.detailJournalId();
            Long emplacementId = affectationTsirairay.emplacementId();
            Integer quantiteAPlacer = affectationTsirairay.nombreConditionnements();

            DetailJournal detailJournal = detailJournalRepository
                    .findById(detailJournalId)
                    .orElseThrow(() -> new ResponseStatusException(
                            HttpStatus.NOT_FOUND,
                            "Detail journal introuvable : " + detailJournalId));

            Emplacement emplacement = emplacementRepository
                    .findById(emplacementId)
                    .orElseThrow(() -> new ResponseStatusException(
                            HttpStatus.NOT_FOUND,
                            "Emplacement introuvable : " + emplacementId));

            long stockActuelle = mouvementStockRepository.calculerNombreConditionnementsPresents(emplacementId);
            stockActuelle += quantitesPlanifieesParEmplacement.getOrDefault(emplacementId, 0L);

            // AJOUT : recuperer la configuration de palette depuis l'article a placer.
            ArticleConditionnement articleConditionnementAPlacer = detailJournal.getArticle()
                    .getArticleConditionnements().get(0);
            PaletteConditionnement paletteConditionnement = palelConditionnementRepository
                    .findByArticleConditionnementId(articleConditionnementAPlacer.getId())
                    .orElseThrow(() -> new ResponseStatusException(
                            HttpStatus.INTERNAL_SERVER_ERROR,
                            "Aucune capacite de palette n'est configuree pour le conditionnement "
                                    + articleConditionnementAPlacer.getId()));

            // AJOUT : capacite maximale de l'emplacement en conditionnements.
            Integer capacitePalette = paletteConditionnement.getQuantite();

            List<Article> ListeDesArticlesPresentSurEmplacementEnCours = mouvementStockRepository
                    .findArticlesPresentsByEmplacementId(emplacementId);

            // Verifier les articles deja en base et ceux deja prepares dans ce JSON.
            boolean autreArticlePresent = false;
            for (Article articlePresent : ListeDesArticlesPresentSurEmplacementEnCours) {
                if (!detailJournal.getArticle().getId().equals(articlePresent.getId())) {
                    autreArticlePresent = true;
                }
            }
            Long articlePlanifieId = articlePlanifieParEmplacement.get(emplacementId);
            if (articlePlanifieId != null && !detailJournal.getArticle().getId().equals(articlePlanifieId)) {
                autreArticlePresent = true;
            }

            // AJOUT : quantites calculees pour l'emplacement choisi et la reserve.
            long quantiteQuiPeutRentrer;
            long quantiteEnReserve;

            if (autreArticlePresent) {
                // Un article different occupe deja la palette : toute la quantite
                // reste en reserve sans emplacement physique.
                quantiteQuiPeutRentrer = 0;
                quantiteEnReserve = quantiteAPlacer;
            } else {
                // Palette vide ou contenant le meme article : utiliser uniquement la
                // capacite qui reste disponible.
                long placeRestante = Math.max(capacitePalette - stockActuelle, 0);
                quantiteQuiPeutRentrer = Math.min(quantiteAPlacer, placeRestante);
                quantiteEnReserve = quantiteAPlacer - quantiteQuiPeutRentrer;
            }

            // Creer le mouvement vers l'emplacement pour la partie qui peut entrer.
            if (quantiteQuiPeutRentrer > 0) {
                int nombreConditionnements = Math.toIntExact(quantiteQuiPeutRentrer);
                int capaciteEnPieces = Math.multiplyExact(
                        nombreConditionnements,
                        articleConditionnementAPlacer.getQuantitePieceStandard());
                int piecesRestantes = piecesRestantesParDetail.get(detailJournalId);
                int piecesAffectees = Math.min(piecesRestantes, capaciteEnPieces);
                piecesRestantesParDetail.put(detailJournalId, piecesRestantes - piecesAffectees);

                mouvementsAPreparer.add(new MouvementStock(
                        typeMouvementEntree,
                        emplacement,
                        utilisateur,
                        nombreConditionnements,
                        articleConditionnementAPlacer,
                        piecesAffectees,
                        dateMouvement,
                        "Entree en stock du journal " + journalMouvement.getReference(),
                        detailJournal,
                        false));

                // Memoriser cette quantite pour les lignes suivantes du meme JSON.
                quantitesPlanifieesParEmplacement.merge(
                        emplacementId, // 1
                        quantiteQuiPeutRentrer, // 150
                        Long::sum);
                articlePlanifieParEmplacement.put(emplacementId, detailJournal.getArticle().getId());
            }

            // Creer un second mouvement sans emplacement pour le surplus en reserve.
            if (quantiteEnReserve > 0) {
                int nombreConditionnements = Math.toIntExact(quantiteEnReserve);
                int capaciteEnPieces = Math.multiplyExact(
                        nombreConditionnements,
                        articleConditionnementAPlacer.getQuantitePieceStandard());
                int piecesRestantes = piecesRestantesParDetail.get(detailJournalId);
                int piecesAffectees = Math.min(piecesRestantes, capaciteEnPieces);
                piecesRestantesParDetail.put(detailJournalId, piecesRestantes - piecesAffectees);

                mouvementsAPreparer.add(new MouvementStock(
                        typeMouvementEntree,
                        null,
                        utilisateur,
                        nombreConditionnements,
                        articleConditionnementAPlacer,
                        piecesAffectees,
                        dateMouvement,
                        "Entree en reserve du journal " + journalMouvement.getReference(),
                        detailJournal,
                        true));
            }
        }

        // Verifier que la quantite reelle de chaque detail a ete entierement repartie.
        checkPiecesRestantes(piecesRestantesParDetail);
        journalStatutService.changerStatut(journalMouvement, StatutJournalMouvementCode.AFFECTEE, utilisateur);
        // Un seul enregistrement pour tous les mouvements. La transaction annule tout
        // si l'une des insertions echoue.
        return mouvementStockRepository.saveAll(mouvementsAPreparer)
                .stream()
                .map(this::versResponse)
                .toList();
    }

    // Verrouille les emplacements vises, toujours dans le meme ordre (identifiant
    // croissant). Les lignes sans emplacement sont refusees plus loin, avec leur
    // message.
    private void verrouillerEmplacements(List<AffectationStockRequest> affectations) {
        affectations.stream()
                .filter(affectation -> affectation != null && affectation.emplacementId() != null)
                .map(AffectationStockRequest::emplacementId)
                .distinct()
                .sorted()
                .forEach(emplacementId -> emplacementRepository.findByIdForUpdate(emplacementId)
                        .orElseThrow(() -> new ResponseStatusException(
                                HttpStatus.NOT_FOUND,
                                "Emplacement introuvable : " + emplacementId)));
    }

    // Duree maximale de la periode demandee : la liste contient un mouvement par
    // ligne, elle grossit avec la periode.
    private static final long PERIODE_MAX_JOURS = 31;

    // Liste de base de l'entrepot (solde initial + mouvements de la periode) :
    // sans date, le jour courant est utilise; sans fin, la periode se limite au
    // jour de debut. La fin est incluse.
    public List<ActiviteEmplacementResponse> calculerActivite(LocalDate debut, LocalDate fin) {
        LocalDate jourDebut = debut != null ? debut : LocalDate.now();
        LocalDate jourFin = fin != null ? fin : jourDebut;

        if (jourFin.isBefore(jourDebut)) {
            throw new ResponseStatusException(
                    HttpStatus.BAD_REQUEST,
                    "La date de fin doit etre posterieure ou egale a la date de debut");
        }

        long jours = java.time.temporal.ChronoUnit.DAYS.between(jourDebut, jourFin) + 1;
        if (jours > PERIODE_MAX_JOURS) {
            throw new ResponseStatusException(
                    HttpStatus.BAD_REQUEST,
                    "La periode ne peut pas depasser " + PERIODE_MAX_JOURS + " jours");
        }

        return mouvementStockRepository
                .listerActivite(
                        jourDebut.atStartOfDay(),
                        jourFin.plusDays(1).atStartOfDay())
                .stream()
                .map(ligne -> new ActiviteEmplacementResponse(
                        ligne.getId(),
                        ligne.getEmplacementId(),
                        ligne.getArticleId(),
                        ligne.getNomArticle(),
                        ligne.getDateMouvement(),
                        ligne.getTypeMouvement(),
                        ligne.getQuantite(),
                        ligne.getJournalReference(),
                        ligne.getMatricule()))
                .toList();
    }

    // Duree maximale d'une synthese : un an (bissextile compris).
    private static final long SYNTHESE_MAX_JOURS = 366;

    // Totaux de l'accueil : la periode [debut, fin[ (fin exclue) et la periode
    // precedente
    // de meme duree, qui se termine au debut de la premiere. Les additions sont
    // faites
    // par la base : le navigateur ne telecharge plus la liste des mouvements.
    public SyntheseMouvementsResponse synthese(LocalDate debut, LocalDate fin) {
        if (!fin.isAfter(debut)) {
            throw new ResponseStatusException(
                    HttpStatus.BAD_REQUEST,
                    "La date de fin doit etre posterieure a la date de debut");
        }

        long jours = java.time.temporal.ChronoUnit.DAYS.between(debut, fin);
        if (jours > SYNTHESE_MAX_JOURS) {
            throw new ResponseStatusException(
                    HttpStatus.BAD_REQUEST,
                    "La periode ne peut pas depasser " + SYNTHESE_MAX_JOURS + " jours");
        }

        LocalDate debutPrecedente = debut.minusDays(jours);
        return new SyntheseMouvementsResponse(
                versPeriode(mouvementStockRepository.synthesePeriode(debut.atStartOfDay(), fin.atStartOfDay())),
                versPeriode(mouvementStockRepository.synthesePeriode(
                        debutPrecedente.atStartOfDay(), debut.atStartOfDay())));
    }

    private PeriodeSynthese versPeriode(SynthesePeriodeProjection totaux) {
        return new PeriodeSynthese(totaux.getEntrees(), totaux.getSorties(), totaux.getNombreMouvements());
    }

    // Pieces entrees et sorties des 12 mois d'une annee (les mois sans mouvement
    // sont a 0).
    public List<PointMensuelResponse> serieMensuelle(int annee) {
        if (annee < 2000 || annee > 2100) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Annee invalide : " + annee);
        }

        Map<Integer, PointMensuelResponse> parMois = new HashMap<>();
        for (PointMensuelProjection point : mouvementStockRepository.sommesParMois(
                LocalDate.of(annee, 1, 1).atStartOfDay(),
                LocalDate.of(annee + 1, 1, 1).atStartOfDay())) {
            parMois.put(point.getMois(),
                    new PointMensuelResponse(point.getMois(), point.getEntrees(), point.getSorties()));
        }

        List<PointMensuelResponse> serie = new ArrayList<>();
        for (int mois = 1; mois <= 12; mois++) {
            serie.add(parMois.getOrDefault(mois, new PointMensuelResponse(mois, 0L, 0L)));
        }
        return serie;
    }

    // Consultation de tous les mouvements existants.
    public List<MouvementStockResponse> findAll() {
        return mouvementStockRepository.findAll()
                .stream()
                .map(this::versResponse)
                .toList();
    }

    // Consultation des mouvements d'entree sans supposer que leur identifiant vaut
    // 1.
    public List<MouvementStockResponse> getAllEntry() {
        return mouvementStockRepository
                .findAllByTypeMouvementNomTypeMouvement(TYPE_MOUVEMENT_ENTREE)
                .stream()
                .map(this::versResponse)
                .toList();
    }

    // Un mouvement de reserve n'a pas d'emplacement : son emplacementId est null.
    private MouvementStockResponse versResponse(MouvementStock mouvementStock) {
        Long emplacementId = mouvementStock.getEmplacement() == null
                ? null
                : mouvementStock.getEmplacement().getId();

        return new MouvementStockResponse(
                mouvementStock.getId(),
                mouvementStock.getDetailJournal().getId(),
                emplacementId,
                mouvementStock.getNombreConditionnements(),
                mouvementStock.getQuantitePiecesReelle(),
                mouvementStock.getDateMouvement(),
                mouvementStock.isEnReserve(),
                mouvementStock.getTypeMouvement() == null
                        ? null
                        : mouvementStock.getTypeMouvement().getNomTypeMouvement());
    }

    @Transactional
    public List<MouvementStockResponse> validerSortie(Long journalId) {
        List<MouvementStock> mouvements = new ArrayList<>();
        // Verrou sur le journal : deux validations simultanees sont serialisees.
        JournalMouvement journal = journalMouvementRepository.findByIdForUpdate(journalId).orElseThrow(
                () -> new ResponseStatusException(HttpStatus.NOT_FOUND, "Le journal sortie n'existe pas."));

        if (!"SORTIE".equals(
                journal.getTypeMouvementJournal().getNomTypeMouvement())) {

            throw new ResponseStatusException(
                    HttpStatus.BAD_REQUEST,
                    "Le journal n'est pas de type sortie");
        }

        // Une sortie deja cloturee ne peut pas etre validee une seconde fois.
        if (StatutJournalMouvementCode.CLOTURE.getNom().equals(journal.getStatut().getNom())) {
            throw new ResponseStatusException(
                    HttpStatus.CONFLICT,
                    "Cette sortie est deja cloturee");
        }
        // Le picking actif le plus recent du journal. Il peut ne pas exister : si
        // rien n'etait disponible a la generation, aucun picking n'a ete cree et
        // toute la commande est un reste (aucun mouvement de stock a ecrire).
        Optional<Picking> pickingTrouve = pickingRepository.findFirstByJournalMouvementIdAndStatutInOrderByIdDesc(
                journalId,
                List.of(StatutPickingCode.GENERE, StatutPickingCode.EN_COURS, StatutPickingCode.TERMINE));

        if (pickingTrouve.isPresent()) {
            Picking picking = pickingTrouve.get();

            // Une ligne encore RESERVEE n'a pas ete traitee : l'operateur doit soit
            // la prelever, soit indiquer qu'il n'y a aucun produit ("0"). Sinon on
            // fermerait par erreur des lignes que personne n'a regardees.
            for (LignePicking lignePicking : picking.getLignes()) {
                if (lignePicking.getStatutCode() == StatutLignePickingCode.RESERVEE) {
                    throw new ResponseStatusException(
                            HttpStatus.CONFLICT,
                            "La ligne " + lignePicking.getId()
                                    + " n'a pas ete traitee : prelevez-la ou indiquez qu'il n'y a aucun produit");
                }
            }

            TypeMouvementStock typeMouvementSortie = typeMouvementStockRepository.findByNomTypeMouvement("SORTIE")
                    .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND,
                            "Le type de mouvement SORTIE n'est pas configure"));

            for (LignePicking lignePicking : picking.getLignes()) {
                // Seuls les prelevements reels produisent des mouvements : une ligne
                // IMPOSSIBLE n'en a aucun, et on n'ecrit jamais de mouvement a 0.
                List<Prelevement> prelevements = prelevementRepository.findAllByLignePickingId(lignePicking.getId());

                for (Prelevement prelevement : prelevements) {

                    Integer quantitePieces = prelevement.getQuantitePiecesPrelevees();

                    Integer quantitePieceStandard = lignePicking
                            .getArticleConditionnement()
                            .getQuantitePieceStandard();

                    if (quantitePieces % quantitePieceStandard != 0) {
                        throw new ResponseStatusException(
                                HttpStatus.BAD_REQUEST,
                                "La quantité prélevée de la ligne "
                                        + lignePicking.getId()
                                        + " ne correspond pas à un nombre entier "
                                        + "de conditionnements");
                    }

                    Integer nombreConditionnements = quantitePieces / quantitePieceStandard;

                    MouvementStock mouvement = new MouvementStock(
                            typeMouvementSortie,
                            prelevement.getEmplacement(),
                            picking.getUser(),
                            nombreConditionnements,
                            lignePicking.getArticleConditionnement(),
                            quantitePieces,
                            LocalDateTime.now(),
                            "Sortie du journal " + journal.getReference(),
                            lignePicking.getDetailJournalSource(),
                            false);

                    mouvements.add(mouvement);
                }
            }

            // Une ligne partiellement prelevee est terminee avec ce qui a ete pris :
            // elle ne doit plus compter comme reservation (le manque va dans le bon).
            for (LignePicking lignePicking : picking.getLignes()) {
                if (lignePicking.getStatutCode() == StatutLignePickingCode.EN_COURS) {
                    lignePickingStatutService.changerStatut(lignePicking, StatutLignePickingCode.PRELEVEE);
                }
            }
        }

        List<MouvementStock> mouvementsEnregistres = mouvements.isEmpty()
                ? new ArrayList<>()
                : mouvementStockRepository.saveAll(mouvements);

        // Le manque (demande - prelevements reels) devient un nouveau bon de sortie,
        // comme si le client avait redemande. Aucun bon si tout est servi.
        bonResteService.creerBonReste(journal);

        // La validation de la sortie est l'etape finale : le journal est cloture.
        journalStatutService.changerStatut(journal, StatutJournalMouvementCode.CLOTURE);

        return mouvementsEnregistres
                .stream()
                .map(this::versResponse)
                .toList();
    }

}
