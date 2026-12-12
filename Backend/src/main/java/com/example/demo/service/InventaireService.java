package com.example.demo.service;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;

import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.web.server.ResponseStatusException;

import com.example.demo.dto.inventaire.ControleInventaireResponse;
import com.example.demo.dto.inventaire.LigneControleInventaireResponse;
import com.example.demo.entity.Article;
import com.example.demo.entity.ArticleConditionnement;
import com.example.demo.entity.ComptageInventaire;
import com.example.demo.entity.DetailJournal;
import com.example.demo.entity.Emplacement;
import com.example.demo.entity.JournalMouvement;
import com.example.demo.entity.Rack;
import com.example.demo.entity.User;
import com.example.demo.entity.UserJournalMouvement;
import com.example.demo.projection.LotEmplacementProjection;
import com.example.demo.repository.ArticleConditionnementRepository;
import com.example.demo.repository.ComptageInventaireRepository;
import com.example.demo.repository.JournalMouvementRepository;
import com.example.demo.repository.StockRepository;
import com.example.demo.repository.UserJournalMouvementRepository;

@Service
public class InventaireService {
        private final JournalMouvementRepository journalMouvementRepository;
        private final ComptageInventaireRepository comptageInventaireRepository;
        private final StockRepository stockRepository;
        private final UserJournalMouvementRepository userJournalMouvementRepository;
        private final ArticleConditionnementRepository articleConditionnementRepository;

        public InventaireService(JournalMouvementRepository journalMouvementRepository,
                        ComptageInventaireRepository comptageInventaireRepository,
                        StockRepository stockRepository,
                        UserJournalMouvementRepository userJournalMouvementRepository,
                        ArticleConditionnementRepository articleConditionnementRepository) {
                this.journalMouvementRepository = journalMouvementRepository;
                this.comptageInventaireRepository = comptageInventaireRepository;
                this.stockRepository = stockRepository;
                this.userJournalMouvementRepository = userJournalMouvementRepository;
                this.articleConditionnementRepository = articleConditionnementRepository;
        }

        // fonction pour recuperer l'inventaire global
        public List<LigneControleInventaireResponse> getInventaireLignes(Long journalId) {

                // 1. Vérifier que le journal existe
                JournalMouvement journalMouvement = journalMouvementRepository
                                .findById(journalId)
                                .orElseThrow(() -> new ResponseStatusException(
                                                HttpStatus.NOT_FOUND,
                                                "Journal mouvement introuvable"));

                // 2. Vérifier qu'il s'agit bien d'un inventaire
                if (!"INVENTAIRE".equalsIgnoreCase(
                                journalMouvement.getTypeMouvementJournal().getNomTypeMouvement())) {

                        throw new ResponseStatusException(
                                        HttpStatus.BAD_REQUEST,
                                        "Ce journal n'est pas un journal d'inventaire");
                }

                // 3. Récupérer tous les comptages effectués dans ce journal
                List<ComptageInventaire> comptages = comptageInventaireRepository
                                .findAllByDetailJournalJournalMouvementId(journalId);

                List<LigneControleInventaireResponse> lignes = new ArrayList<>();

                // Ce qui a été compté, par emplacement : les lots (article + DLC + DLV)
                // et les articles comptés à l'ancienne, sans dates.
                Map<Long, Set<String>> lotsComptes = new HashMap<>();
                Map<Long, Set<Long>> articlesSansDates = new HashMap<>();
                // Premier comptage de chaque emplacement : date du stock attendu.
                Map<Long, LocalDateTime> debutComptage = new HashMap<>();
                Map<Long, Emplacement> emplacementsInventories = new LinkedHashMap<>();

                // 4. Construire une ligne de contrôle pour chaque comptage
                for (ComptageInventaire comptage : comptages) {

                        DetailJournal detailJournal = comptage.getDetailJournal();
                        Article article = detailJournal.getArticle();
                        Emplacement emplacement = comptage.getEmplacement();
                        Rack rack = emplacement.getRack();

                        // Stock que le système pensait avoir au moment du comptage (photo
                        // prise au premier scan). Un comptage ancien n'a pas de photo :
                        // on retombe alors sur le stock actuel.
                        Integer quantiteTheorique = comptage.getQuantiteTheorique() != null
                                        ? comptage.getQuantiteTheorique()
                                        : stockRepository.trouverQuantiteTheorique(
                                                        article.getId(),
                                                        emplacement.getId());

                        // Stock réellement compté par l'opérateur
                        Integer quantiteComptee = comptage.getQuantiteComptee();

                        // Positif = surplus, négatif = manque
                        Long ecart = (long) (quantiteComptee - quantiteTheorique);

                        // L'opérateur est facultatif en base (comptages anciens).
                        User operateur = comptage.getUser();

                        ArticleConditionnement conditionnement = conditionnementDe(article.getId());

                        LigneControleInventaireResponse ligne = new LigneControleInventaireResponse(
                                        emplacement.getId(),
                                        emplacement.getNomEmplacement(),
                                        rack.getNomRack(),
                                        emplacement.getNumeroEtage(),
                                        article.getId(),
                                        article.getNomArticle(),
                                        quantiteTheorique,
                                        quantiteComptee,
                                        ecart,
                                        operateur == null ? null : operateur.getUsername(),
                                        operateur == null ? null : operateur.getId(),
                                        operateur == null ? null : operateur.getImageUser(),
                                        comptage.getDlc(),
                                        comptage.getDlv(),
                                        false,
                                        nomConditionnement(conditionnement),
                                        piecesParConditionnement(conditionnement));

                        lignes.add(ligne);

                        Long emplacementId = emplacement.getId();
                        emplacementsInventories.putIfAbsent(emplacementId, emplacement);
                        if (comptage.getDlc() == null) {
                                articlesSansDates.computeIfAbsent(emplacementId, id -> new HashSet<>())
                                                .add(article.getId());
                        } else {
                                lotsComptes.computeIfAbsent(emplacementId, id -> new HashSet<>())
                                                .add(cleLot(article.getId(), comptage.getDlc(), comptage.getDlv()));
                        }
                        LocalDateTime date = comptage.getDateComptage();
                        if (date != null) {
                                debutComptage.merge(emplacementId, date,
                                                (a, b) -> a.isBefore(b) ? a : b);
                        }
                }

                // 5. Lots attendus mais jamais scannés, dans les emplacements inventoriés.
                // Un emplacement que personne n'a compté est ignoré : on ne sait pas
                // s'il a été oublié. Dans un emplacement compté, un lot absent vaut 0.
                for (Emplacement emplacement : emplacementsInventories.values()) {
                        Long emplacementId = emplacement.getId();
                        LocalDateTime date = debutComptage.getOrDefault(emplacementId, LocalDateTime.now());
                        Set<String> comptes = lotsComptes.getOrDefault(emplacementId, Set.of());
                        Set<Long> sansDates = articlesSansDates.getOrDefault(emplacementId, Set.of());

                        for (LotEmplacementProjection lot : stockRepository.trouverLotsEmplacement(emplacementId, date)) {
                                if (sansDates.contains(lot.getArticleId())
                                                || comptes.contains(cleLot(lot.getArticleId(), lot.getDlc(), lot.getDlv()))) {
                                        continue;
                                }
                                int attendu = lot.getQuantite() == null ? 0 : lot.getQuantite();
                                ArticleConditionnement conditionnement = conditionnementDe(lot.getArticleId());
                                lignes.add(new LigneControleInventaireResponse(
                                                emplacementId,
                                                emplacement.getNomEmplacement(),
                                                emplacement.getRack().getNomRack(),
                                                emplacement.getNumeroEtage(),
                                                lot.getArticleId(),
                                                lot.getNomArticle(),
                                                attendu,
                                                0,
                                                (long) -attendu,
                                                null,
                                                null,
                                                null,
                                                lot.getDlc(),
                                                lot.getDlv(),
                                                true,
                                                nomConditionnement(conditionnement),
                                                piecesParConditionnement(conditionnement)));
                        }
                }

                return lignes;
        }

        // Conditionnement standard d'un article (le premier enregistre), ou null.
        private ArticleConditionnement conditionnementDe(Long articleId) {
                return articleConditionnementRepository.findFirstByArticleIdOrderByIdAsc(articleId).orElse(null);
        }

        private static String nomConditionnement(ArticleConditionnement conditionnement) {
                return conditionnement == null ? null
                                : conditionnement.getTypeConditionnement().getNomConditionnement();
        }

        private static Integer piecesParConditionnement(ArticleConditionnement conditionnement) {
                return conditionnement == null ? null : conditionnement.getQuantitePieceStandard();
        }

        private static String cleLot(Long articleId, LocalDate dlc, LocalDate dlv) {
                return articleId + "|" + dlc + "|" + dlv;
        }

        // fonction pour récuperer l'inventaire complet
        public ControleInventaireResponse constructInventaire(Long journalId) {
                List<LigneControleInventaireResponse> ligneControleInventaireResponses = getInventaireLignes(journalId);
                JournalMouvement journal = journalMouvementRepository.findById(journalId)
                                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND,
                                                "journal introuvable"));
                List<UserJournalMouvement> userJournalMouvements = userJournalMouvementRepository
                                .findAllByJournalMouvementIdOrderByDateDebutAsc(journalId);
                return new ControleInventaireResponse(journalId, journal.getReference(),
                                journal.getStatut().getNom(), userJournalMouvements.size(),
                                ligneControleInventaireResponses);

        }

}
