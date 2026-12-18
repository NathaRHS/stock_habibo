package com.example.demo.service;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyLong;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.lenient;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import java.time.LocalDate;
import java.util.List;
import java.util.Optional;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.ArgumentCaptor;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.http.HttpStatus;
import org.springframework.web.server.ResponseStatusException;

import com.example.demo.dto.inventaire.AjustementInventaireRequest;
import com.example.demo.dto.inventaire.AjustementInventaireResponse;
import com.example.demo.dto.inventaire.LigneControleInventaireResponse;
import com.example.demo.entity.ArticleConditionnement;
import com.example.demo.entity.DetailJournal;
import com.example.demo.entity.JournalMouvement;
import com.example.demo.entity.MouvementStock;
import com.example.demo.entity.StatutJournalMouvement;
import com.example.demo.entity.StatutJournalMouvementCode;
import com.example.demo.entity.TypeMouvementJournal;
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

/** Reajustement du stock apres inventaire : sens, repartition par lot, cas refuses. */
@ExtendWith(MockitoExtension.class)
class AjustementInventaireServiceTest {

    private static final LocalDate DLC = LocalDate.of(2027, 3, 12);
    private static final LocalDate DLV = LocalDate.of(2027, 3, 1);

    @Mock private JournalMouvementRepository journalRepository;
    @Mock private InventaireService inventaireService;
    @Mock private StockRepository stockRepository;
    @Mock private DetailJournalRepository detailJournalRepository;
    @Mock private EmplacementRepository emplacementRepository;
    @Mock private ArticleConditionnementRepository conditionnementRepository;
    @Mock private TypeMouvementStockRepository typeMouvementRepository;
    @Mock private MouvementStockRepository mouvementRepository;
    @Mock private UserRepository userRepository;
    @Mock private JournalStatutService journalStatutService;

    private AjustementInventaireService service;
    private final TypeMouvementStock positif = new TypeMouvementStock("AJUSTEMENT_POSITIF", (short) 1);
    private final TypeMouvementStock negatif = new TypeMouvementStock("AJUSTEMENT_NEGATIF", (short) -1);

    @BeforeEach
    void preparer() {
        service = new AjustementInventaireService(journalRepository, inventaireService, stockRepository,
                detailJournalRepository, emplacementRepository, conditionnementRepository,
                typeMouvementRepository, mouvementRepository, userRepository, journalStatutService);
    }

    @Test
    void unManqueEstRetireDesLotsDuPlusAncienAuPlusRecent() {
        JournalMouvement journal = inventaire("VALIDE");
        preparerContexte(journal);
        when(inventaireService.getInventaireLignes(1L)).thenReturn(List.of(ligne(-5)));
        // Lot 11 : 3 pieces (le plus ancien), lot 12 : 10 pieces.
        when(stockRepository.trouverLotsSources(10L, 100L, DLC, DLV))
                .thenReturn(List.of(source(11L, 3), source(12L, 10)));

        AjustementInventaireResponse reponse = service.ajuster(1L, null, "ADM-1");

        List<MouvementStock> mouvements = mouvementsEnregistres();
        assertThat(mouvements).hasSize(2);
        assertThat(mouvements).allMatch(m -> m.getTypeMouvement() == negatif);
        assertThat(mouvements.get(0).getQuantitePiecesReelle()).isEqualTo(3);
        assertThat(mouvements.get(1).getQuantitePiecesReelle()).isEqualTo(2);
        assertThat(reponse.lots().get(0).resultat()).isEqualTo("AJUSTE");
        assertThat(reponse.lots().get(0).applique()).isEqualTo(-5);
        verify(journalStatutService).changerStatut(eq(journal), eq(StatutJournalMouvementCode.CLOTURE), any(User.class));
    }

    @Test
    void unManquePlusGrandQueLeStockRestantEstPartiel() {
        JournalMouvement journal = inventaire("VALIDE");
        preparerContexte(journal);
        when(inventaireService.getInventaireLignes(1L)).thenReturn(List.of(ligne(-5)));
        when(stockRepository.trouverLotsSources(10L, 100L, DLC, DLV)).thenReturn(List.of(source(11L, 2)));

        AjustementInventaireResponse reponse = service.ajuster(1L, null, "ADM-1");

        assertThat(reponse.lots().get(0).resultat()).isEqualTo("PARTIEL");
        assertThat(reponse.lots().get(0).applique()).isEqualTo(-2);
    }

    @Test
    void unSurplusEstAjouteAuLotDOrigine() {
        JournalMouvement journal = inventaire("VALIDE");
        preparerContexte(journal);
        when(inventaireService.getInventaireLignes(1L)).thenReturn(List.of(ligne(4)));
        when(stockRepository.trouverLotCible(10L, 100L, DLC, DLV)).thenReturn(List.of(11L));

        AjustementInventaireResponse reponse = service.ajuster(1L, null, "ADM-1");

        List<MouvementStock> mouvements = mouvementsEnregistres();
        assertThat(mouvements).hasSize(1);
        assertThat(mouvements.get(0).getTypeMouvement()).isSameAs(positif);
        assertThat(mouvements.get(0).getQuantitePiecesReelle()).isEqualTo(4);
        // 4 pieces dans des boites de 6 : une boite entamee.
        assertThat(mouvements.get(0).getNombreConditionnements()).isEqualTo(1);
        assertThat(reponse.mouvementsCrees()).isEqualTo(1);
    }

    @Test
    void unSurplusDUnLotJamaisRecuEstIgnore() {
        JournalMouvement journal = inventaire("VALIDE");
        preparerContexte(journal);
        when(inventaireService.getInventaireLignes(1L)).thenReturn(List.of(ligne(4)));
        when(stockRepository.trouverLotCible(10L, 100L, DLC, DLV)).thenReturn(List.of());

        AjustementInventaireResponse reponse = service.ajuster(1L, null, "ADM-1");

        assertThat(mouvementsEnregistres()).isEmpty();
        assertThat(reponse.lots().get(0).resultat()).isEqualTo("IGNORE");
    }

    @Test
    void uneSelectionVideClotureSansToucherAuStock() {
        JournalMouvement journal = inventaire("VALIDE");
        preparerContexte(journal);
        when(inventaireService.getInventaireLignes(1L)).thenReturn(List.of(ligne(-5)));

        AjustementInventaireResponse reponse = service.ajuster(1L, new AjustementInventaireRequest(List.of()), "ADM-1");

        assertThat(mouvementsEnregistres()).isEmpty();
        assertThat(reponse.lots()).isEmpty();
        verify(stockRepository, never()).trouverLotsSources(anyLong(), anyLong(), any(), any());
        verify(journalStatutService).changerStatut(eq(journal), eq(StatutJournalMouvementCode.CLOTURE), any(User.class));
    }

    @Test
    void unInventaireDejaReajusteEstRefuse() {
        JournalMouvement journal = inventaire("CLOTURE");
        when(journalRepository.findByIdForUpdate(1L)).thenReturn(Optional.of(journal));

        assertThatThrownBy(() -> service.ajuster(1L, null, "ADM-1"))
                .isInstanceOf(ResponseStatusException.class)
                .satisfies(e -> assertThat(((ResponseStatusException) e).getStatusCode()).isEqualTo(HttpStatus.CONFLICT));
        verify(mouvementRepository, never()).saveAll(any());
    }

    @Test
    void unInventaireNonValideEstRefuse() {
        JournalMouvement journal = inventaire("EN ATTENTE");
        when(journalRepository.findByIdForUpdate(1L)).thenReturn(Optional.of(journal));

        assertThatThrownBy(() -> service.ajuster(1L, null, "ADM-1"))
                .isInstanceOf(ResponseStatusException.class);
        verify(mouvementRepository, never()).saveAll(any());
    }

    // ----------------------------------------------------------------------

    private JournalMouvement inventaire(String statut) {
        JournalMouvement journal = mock(JournalMouvement.class);
        TypeMouvementJournal type = mock(TypeMouvementJournal.class);
        StatutJournalMouvement statutJournal = mock(StatutJournalMouvement.class);
        when(journal.getTypeMouvementJournal()).thenReturn(type);
        when(type.getNomTypeMouvement()).thenReturn("INVENTAIRE");
        when(journal.getStatut()).thenReturn(statutJournal);
        when(statutJournal.getNom()).thenReturn(statut);
        lenient().when(journal.getReference()).thenReturn("INV-001");
        return journal;
    }

    private void preparerContexte(JournalMouvement journal) {
        when(journalRepository.findByIdForUpdate(1L)).thenReturn(Optional.of(journal));
        when(userRepository.findByMatricule("ADM-1")).thenReturn(Optional.of(mock(User.class)));
        when(typeMouvementRepository.findByNomTypeMouvement("AJUSTEMENT_POSITIF")).thenReturn(Optional.of(positif));
        when(typeMouvementRepository.findByNomTypeMouvement("AJUSTEMENT_NEGATIF")).thenReturn(Optional.of(negatif));
        ArticleConditionnement conditionnement = mock(ArticleConditionnement.class);
        lenient().when(conditionnement.getQuantitePieceStandard()).thenReturn(6);
        lenient().when(conditionnementRepository.findFirstByArticleIdOrderByIdAsc(10L))
                .thenReturn(Optional.of(conditionnement));
        lenient().when(detailJournalRepository.getReferenceById(anyLong())).thenReturn(mock(DetailJournal.class));
    }

    private static LigneControleInventaireResponse ligne(long ecart) {
        int theorique = 20;
        return new LigneControleInventaireResponse(100L, "A-01", "RACK-A", 1, 10L, "Coca-Cola",
                theorique, (int) (theorique + ecart), ecart, null, null, null, DLC, DLV, false, "Carton", 6);
    }

    private static LotSourceProjection source(Long detailJournalId, int quantite) {
        return new LotSourceProjection() {
            public Long getDetailJournalId() {
                return detailJournalId;
            }

            public Integer getQuantite() {
                return quantite;
            }
        };
    }

    @SuppressWarnings("unchecked")
    private List<MouvementStock> mouvementsEnregistres() {
        ArgumentCaptor<List<MouvementStock>> capture = ArgumentCaptor.forClass(List.class);
        verify(mouvementRepository).saveAll(capture.capture());
        return capture.getValue();
    }
}
