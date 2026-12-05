package com.example.demo.service;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyLong;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.lenient;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import java.time.LocalDateTime;
import java.util.Optional;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.http.HttpStatus;
import org.springframework.web.server.ResponseStatusException;

import com.example.demo.dto.rangement.LigneRangementResponse;
import com.example.demo.entity.Article;
import com.example.demo.entity.ArticleConditionnement;
import com.example.demo.entity.DetailJournal;
import com.example.demo.entity.Emplacement;
import com.example.demo.entity.JournalMouvement;
import com.example.demo.entity.MouvementStock;
import com.example.demo.entity.Rack;
import com.example.demo.entity.StatutJournalMouvement;
import com.example.demo.entity.TypeEvenementUser;
import com.example.demo.entity.TypeMouvementJournal;
import com.example.demo.entity.TypeMouvementStock;
import com.example.demo.entity.User;
import com.example.demo.repository.JournalMouvementRepository;
import com.example.demo.repository.MouvementStockRepository;
import com.example.demo.repository.UserRepository;

/** Rangement : « c'est posé » sur une ligne d'entree affectee. */
@ExtendWith(MockitoExtension.class)
class RangementServiceTest {

    @Mock private JournalMouvementRepository journalRepository;
    @Mock private MouvementStockRepository mouvementRepository;
    @Mock private UserRepository userRepository;
    @Mock private JournalUserService journalUserService;

    private RangementService service;

    @BeforeEach
    void preparer() {
        service = new RangementService(journalRepository, mouvementRepository, userRepository, journalUserService);
    }

    @Test
    void poserNoteLaDateEtLOperateur() {
        MouvementStock mouvement = mouvement("AFFECTEE");
        User operateur = mock(User.class);
        when(operateur.getUsername()).thenReturn("Rado");
        when(mouvementRepository.findByIdForUpdate(5L)).thenReturn(Optional.of(mouvement));
        when(userRepository.findByMatricule("OPE001")).thenReturn(Optional.of(operateur));

        LigneRangementResponse reponse = service.poser(5L, "OPE001");

        assertThat(mouvement.estRange()).isTrue();
        assertThat(mouvement.getRangeur()).isSameAs(operateur);
        assertThat(reponse.dateRangement()).isNotNull();
        assertThat(reponse.rangeur()).isEqualTo("Rado");
        verify(journalUserService).enregistrerPour(eq(operateur), eq(TypeEvenementUser.PRODUIT_RANGE), any(),
                anyLong(), anyString());
    }

    @Test
    void unProduitDejaPoseEstRefuse() {
        MouvementStock mouvement = mouvement("AFFECTEE");
        mouvement.marquerRange(mock(User.class), LocalDateTime.now());
        when(mouvementRepository.findByIdForUpdate(5L)).thenReturn(Optional.of(mouvement));

        assertThatThrownBy(() -> service.poser(5L, "OPE001"))
                .isInstanceOf(ResponseStatusException.class)
                .satisfies(e -> assertThat(((ResponseStatusException) e).getStatusCode()).isEqualTo(HttpStatus.CONFLICT));
        verify(userRepository, never()).findByMatricule(anyString());
    }

    @Test
    void uneEntreeNonAffecteeEstRefusee() {
        MouvementStock mouvement = mouvement("VALIDE");
        when(mouvementRepository.findByIdForUpdate(5L)).thenReturn(Optional.of(mouvement));

        assertThatThrownBy(() -> service.poser(5L, "OPE001"))
                .isInstanceOf(ResponseStatusException.class)
                .satisfies(e -> assertThat(((ResponseStatusException) e).getStatusCode()).isEqualTo(HttpStatus.CONFLICT));
        assertThat(mouvement.estRange()).isFalse();
    }

    @Test
    void laReserveNeSeRangePas() {
        MouvementStock mouvement = mouvement("AFFECTEE");
        mouvement.setEmplacement(null);
        mouvement.setEnReserve(true);
        when(mouvementRepository.findByIdForUpdate(5L)).thenReturn(Optional.of(mouvement));

        assertThatThrownBy(() -> service.poser(5L, "OPE001"))
                .isInstanceOf(ResponseStatusException.class)
                .satisfies(e -> assertThat(((ResponseStatusException) e).getStatusCode()).isEqualTo(HttpStatus.BAD_REQUEST));
    }

    // ----------------------------------------------------------------------

    private static MouvementStock mouvement(String statut) {
        JournalMouvement journal = mock(JournalMouvement.class);
        TypeMouvementJournal type = mock(TypeMouvementJournal.class);
        StatutJournalMouvement statutJournal = mock(StatutJournalMouvement.class);
        lenient().when(journal.getTypeMouvementJournal()).thenReturn(type);
        lenient().when(type.getNomTypeMouvement()).thenReturn("ENTREE");
        lenient().when(journal.getStatut()).thenReturn(statutJournal);
        lenient().when(statutJournal.getNom()).thenReturn(statut);
        lenient().when(journal.getId()).thenReturn(1L);
        lenient().when(journal.getReference()).thenReturn("ENT-001");

        DetailJournal detail = mock(DetailJournal.class);
        lenient().when(detail.getJournalMouvement()).thenReturn(journal);

        Article article = mock(Article.class);
        lenient().when(article.getNomArticle()).thenReturn("Coca-Cola");
        ArticleConditionnement conditionnement = mock(ArticleConditionnement.class);
        lenient().when(conditionnement.getArticle()).thenReturn(article);

        Rack rack = mock(Rack.class);
        lenient().when(rack.getNomRack()).thenReturn("RACK-A");
        Emplacement emplacement = mock(Emplacement.class);
        lenient().when(emplacement.getRack()).thenReturn(rack);
        lenient().when(emplacement.getNomEmplacement()).thenReturn("A-001");

        return new MouvementStock(new TypeMouvementStock("ENTREE", (short) 1), emplacement, mock(User.class),
                2, conditionnement, 12, LocalDateTime.now(), "Entree", detail, false);
    }
}
