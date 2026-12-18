package com.example.demo.service;

import java.time.LocalDateTime;
import java.util.ArrayList;
import java.util.List;
import java.util.Optional;

import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.server.ResponseStatusException;

import com.example.demo.dto.journal.ParticipantJournalResponse;
import com.example.demo.entity.CibleEvenement;
import com.example.demo.entity.JournalMouvement;
import com.example.demo.entity.NotificationCategorie;
import com.example.demo.entity.NotificationPriorite;
import com.example.demo.entity.NotificationType;
import com.example.demo.entity.Role;
import com.example.demo.entity.StatutJournalMouvement;
import com.example.demo.entity.StatutJournalMouvementCode;
import com.example.demo.entity.StatutParticipation;
import com.example.demo.entity.TypeEvenementUser;
import com.example.demo.entity.User;
import com.example.demo.entity.UserJournalMouvement;
import com.example.demo.repository.JournalMouvementRepository;
import com.example.demo.repository.RoleRepository;
import com.example.demo.repository.UserJournalMouvementRepository;
import com.example.demo.repository.UserRepository;

@Service
@Transactional
public class UserJournalMouvementService {
    private final UserJournalMouvementRepository participationRepository;
    private final JournalMouvementRepository journalRepository;
    private final UserRepository userRepository;
    private final JournalStatutService journalStatutService;
    private final NotificationService notificationService;
    private final RoleRepository roleRepository;
    private final JournalUserService journalUserService;

    public UserJournalMouvementService(
            UserJournalMouvementRepository participationRepository,
            JournalMouvementRepository journalRepository,
            RoleRepository roleRepository,
            UserRepository userRepository,
            JournalStatutService journalStatutService, NotificationService notificationService,
            JournalUserService journalUserService) {
        this.journalUserService = journalUserService;
        this.participationRepository = participationRepository;
        this.notificationService = notificationService;
        this.journalRepository = journalRepository;
        this.userRepository = userRepository;
        this.journalStatutService = journalStatutService;
        this.roleRepository = roleRepository;
    }

    public ParticipantJournalResponse ajouterParticipant(Long journalId, String matricule) {
        JournalMouvement journal = trouverJournal(journalId);
        User user = trouverUtilisateur(matricule);
        verifierSessionOuverte(journal);

        Optional<UserJournalMouvement> existante = participationRepository
                .findByJournalMouvementIdAndUserId(journalId, user.getId());
        boolean premiereFois = existante.isEmpty();

        UserJournalMouvement participation = existante.orElseGet(
                () -> participationRepository.save(new UserJournalMouvement(journal, user)));

        if (participation.getStatutParticipation() == StatutParticipation.TERMINE) {
            throw new ResponseStatusException(
                    HttpStatus.CONFLICT,
                    "Vous avez deja termine votre participation a cette session");
        }

        // Cette methode est aussi appelee a chaque scan : on ne note que le debut.
        if (premiereFois) {
            journalUserService.enregistrerPour(
                    user,
                    TypeEvenementUser.PARTICIPATION_DEBUTEE,
                    CibleEvenement.JOURNAL,
                    journalId,
                    journal.getReference());
        }

        return versResponse(participation);
    }

    
    public ParticipantJournalResponse terminerParticipation(Long journalId, String matricule) {
        JournalMouvement journal = journalRepository.findByIdForUpdate(journalId)
                .orElseThrow(() -> new ResponseStatusException(
                        HttpStatus.NOT_FOUND,
                        "Journal de mouvement introuvable : " + journalId));
        User user = trouverUtilisateur(matricule);
        UserJournalMouvement participation = participationRepository
                .findByJournalMouvementIdAndUserId(journalId, user.getId())
                .orElseThrow(() -> new ResponseStatusException(
                        HttpStatus.CONFLICT,
                        "Aucune participation trouvee pour cet utilisateur"));

        if (participation.getStatutParticipation() == StatutParticipation.TERMINE) {
            return versResponse(participation);
        }

        verifierSessionOuverte(journal);

        participation.setStatutParticipation(StatutParticipation.TERMINE);
        participation.setDateFin(LocalDateTime.now());
        participationRepository.saveAndFlush(participation);

        journalUserService.enregistrerPour(
                user,
                TypeEvenementUser.PARTICIPATION_TERMINEE,
                CibleEvenement.JOURNAL,
                journalId,
                journal.getReference());

        boolean participantActifRestant = participationRepository
                .existsByJournalMouvementIdAndStatutParticipation(
                        journalId,
                        StatutParticipation.EN_COURS);

        if (!participantActifRestant) {
            journalStatutService.changerStatut(journal, StatutJournalMouvementCode.EN_ATTENTE, user);

            // Un inventaire est controle par l'auditeur, une entree par l'administrateur.
            if ("INVENTAIRE".equalsIgnoreCase(journal.getTypeMouvementJournal().getNomTypeMouvement())) {
                for (User auditeur : userRepository.findAllByRoleName("AUDITEUR")) {
                    notificationService.creerInventaireTermine(auditeur, journal);
                }
            } else {
                // Un administrateur peut ne pas être le seul : une notification chacun.
                for (User admin : userRepository.findAllByRoleName("ADMIN")) {
                    notificationService.creer(
                            NotificationCategorie.ENTREE,
                            NotificationType.ENTREE_A_AFFECTER,
                            NotificationPriorite.ATTENTION,
                            admin, journal, null, null);
                }
            }
        }

        return versResponse(participation);
    }

    @Transactional(readOnly = true)
    public List<ParticipantJournalResponse> trouverParticipants(Long journalId) {
        trouverJournal(journalId);
        return participationRepository
                .findAllByJournalMouvementIdOrderByDateDebutAsc(journalId)
                .stream()
                .map(this::versResponse)
                .toList();
    }

    private JournalMouvement trouverJournal(Long journalId) {
        return journalRepository.findById(journalId)
                .orElseThrow(() -> new ResponseStatusException(
                        HttpStatus.NOT_FOUND,
                        "Journal de mouvement introuvable : " + journalId));
    }

    private User trouverUtilisateur(String matricule) {
        if (matricule == null || matricule.isBlank()) {
            throw new ResponseStatusException(HttpStatus.UNAUTHORIZED, "Utilisateur non authentifie");
        }
        return userRepository.findByMatricule(matricule)
                .orElseThrow(() -> new ResponseStatusException(
                        HttpStatus.UNAUTHORIZED,
                        "Utilisateur authentifie introuvable"));
    }

    private void verifierSessionOuverte(JournalMouvement journal) {
        StatutJournalMouvementCode statut = convertirStatut(journal.getStatut());
        if (statut != StatutJournalMouvementCode.EN_COURS
                && statut != StatutJournalMouvementCode.MODIFIE) {
            throw new ResponseStatusException(
                    HttpStatus.CONFLICT,
                    "La session n'accepte plus de participants. Statut actuel : " + statut.getNom());
        }
    }

    private StatutJournalMouvementCode convertirStatut(StatutJournalMouvement statut) {
        try {
            return StatutJournalMouvementCode.depuisNom(statut.getNom());
        } catch (IllegalArgumentException exception) {
            throw new ResponseStatusException(HttpStatus.INTERNAL_SERVER_ERROR, exception.getMessage());
        }
    }

    private ParticipantJournalResponse versResponse(UserJournalMouvement participation) {
        User user = participation.getUser();
        return new ParticipantJournalResponse(
                participation.getId(),
                user.getId(),
                user.getUsername(),
                user.getMatricule(),
                participation.getStatutParticipation(),
                participation.getDateDebut(),
                participation.getDateFin(),
                user.getImageUser());
    }
}
