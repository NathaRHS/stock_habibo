package com.example.demo.service;

import java.time.LocalDateTime;
import java.util.List;

import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.server.ResponseStatusException;

import com.example.demo.dto.rangement.LigneRangementResponse;
import com.example.demo.dto.rangement.RangementJournalResponse;
import com.example.demo.entity.Article;
import com.example.demo.entity.CibleEvenement;
import com.example.demo.entity.DetailJournal;
import com.example.demo.entity.Emplacement;
import com.example.demo.entity.JournalMouvement;
import com.example.demo.entity.MouvementStock;
import com.example.demo.entity.StatutJournalMouvementCode;
import com.example.demo.entity.TypeEvenementUser;
import com.example.demo.entity.User;
import com.example.demo.repository.JournalMouvementRepository;
import com.example.demo.repository.MouvementStockRepository;
import com.example.demo.repository.UserRepository;

/**
 * Rangement physique d'une entree apres son affectation.
 *
 * L'affectation cree un mouvement ENTREE par emplacement choisi : chacun est une
 * consigne pour l'operateur (poser tel article, sur tel emplacement, telle quantite).
 * Quand la marchandise est posee, l'operateur le confirme depuis son telephone :
 * on note la date et qui l'a fait. Le stock, lui, compte deja depuis l'affectation.
 */
@Service
public class RangementService {

    private final JournalMouvementRepository journalRepository;
    private final MouvementStockRepository mouvementRepository;
    private final UserRepository userRepository;
    private final JournalUserService journalUserService;

    public RangementService(
            JournalMouvementRepository journalRepository,
            MouvementStockRepository mouvementRepository,
            UserRepository userRepository,
            JournalUserService journalUserService) {
        this.journalRepository = journalRepository;
        this.mouvementRepository = mouvementRepository;
        this.userRepository = userRepository;
        this.journalUserService = journalUserService;
    }

    @Transactional(readOnly = true)
    public RangementJournalResponse lister(Long journalId) {
        JournalMouvement journal = journalRepository.findById(journalId)
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, "Journal introuvable"));
        if (!estEntree(journal)) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Seule une entrée se range");
        }

        List<LigneRangementResponse> lignes = mouvementRepository.trouverLignesRangement(journalId).stream()
                .map(RangementService::ligne)
                .toList();
        int rangees = (int) lignes.stream().filter(ligne -> ligne.dateRangement() != null).count();

        return new RangementJournalResponse(journal.getId(), journal.getReference(),
                journal.getStatut().getNom(), lignes.size(), rangees, lignes);
    }

    @Transactional
    public LigneRangementResponse poser(Long mouvementId, String matricule) {
        MouvementStock mouvement = mouvementRepository.findByIdForUpdate(mouvementId)
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, "Ligne de rangement introuvable"));
        JournalMouvement journal = mouvement.getDetailJournal().getJournalMouvement();

        if (!estEntree(journal) || mouvement.isEnReserve() || mouvement.getEmplacement() == null
                || !"ENTREE".equalsIgnoreCase(mouvement.getTypeMouvement().getNomTypeMouvement())) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Cette ligne n'est pas un produit à ranger");
        }
        if (!StatutJournalMouvementCode.AFFECTEE.getNom().equalsIgnoreCase(journal.getStatut().getNom())) {
            throw new ResponseStatusException(HttpStatus.CONFLICT, "L'entrée n'est pas encore affectée");
        }
        if (mouvement.estRange()) {
            throw new ResponseStatusException(HttpStatus.CONFLICT, "Ce produit est déjà posé");
        }

        User rangeur = userRepository.findByMatricule(matricule)
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, "Utilisateur introuvable"));
        mouvement.marquerRange(rangeur, LocalDateTime.now());

        Emplacement emplacement = mouvement.getEmplacement();
        journalUserService.enregistrerPour(rangeur, TypeEvenementUser.PRODUIT_RANGE, CibleEvenement.JOURNAL,
                journal.getId(), mouvement.getArticleConditionnement().getArticle().getNomArticle()
                        + " sur " + emplacement.getRack().getNomRack() + " " + emplacement.getNomEmplacement()
                        + " (" + journal.getReference() + ")");

        return ligne(mouvement);
    }

    private static boolean estEntree(JournalMouvement journal) {
        return "ENTREE".equalsIgnoreCase(journal.getTypeMouvementJournal().getNomTypeMouvement());
    }

    private static LigneRangementResponse ligne(MouvementStock mouvement) {
        Emplacement emplacement = mouvement.getEmplacement();
        DetailJournal detail = mouvement.getDetailJournal();
        Article article = mouvement.getArticleConditionnement().getArticle();
        String conditionnement = mouvement.getArticleConditionnement().getTypeConditionnement() == null
                ? null
                : mouvement.getArticleConditionnement().getTypeConditionnement().getNomConditionnement();
        User rangeur = mouvement.getRangeur();

        return new LigneRangementResponse(
                mouvement.getId(),
                article.getId(),
                article.getNomArticle(),
                article.getPhotoUrl(),
                emplacement.getId(),
                emplacement.getNomEmplacement(),
                emplacement.getRack().getNomRack(),
                emplacement.getNumeroEtage(),
                mouvement.getNombreConditionnements(),
                conditionnement,
                mouvement.getQuantitePiecesReelle(),
                detail.getDlc(),
                detail.getDlv(),
                mouvement.getDateRangement(),
                rangeur == null ? null : rangeur.getUsername());
    }
}
