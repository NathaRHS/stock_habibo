package com.example.demo.service;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyLong;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.List;
import java.util.Optional;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.http.HttpStatus;
import org.springframework.web.server.ResponseStatusException;

import com.example.demo.dto.inventaire.LigneControleInventaireResponse;
import com.example.demo.entity.Article;
import com.example.demo.entity.ComptageInventaire;
import com.example.demo.entity.DetailJournal;
import com.example.demo.entity.Emplacement;
import com.example.demo.entity.JournalMouvement;
import com.example.demo.entity.Rack;
import com.example.demo.entity.TypeMouvementJournal;
import com.example.demo.projection.LotEmplacementProjection;
import com.example.demo.repository.ArticleConditionnementRepository;
import com.example.demo.repository.ComptageInventaireRepository;
import com.example.demo.repository.JournalMouvementRepository;
import com.example.demo.repository.StockRepository;
import com.example.demo.repository.UserJournalMouvementRepository;

@ExtendWith(MockitoExtension.class)
class InventaireServiceTest {

    @Mock
    private JournalMouvementRepository journalMouvementRepository;

    @Mock
    private ComptageInventaireRepository comptageInventaireRepository;

    @Mock
    private StockRepository stockRepository;

    @Mock
    private UserJournalMouvementRepository userJournalMouvementRepository;

    @Mock
    private ArticleConditionnementRepository articleConditionnementRepository;

    private InventaireService inventaireService;

    @BeforeEach
    void setUp() {
        inventaireService = new InventaireService(
                journalMouvementRepository,
                comptageInventaireRepository,
                stockRepository,
                userJournalMouvementRepository,
                articleConditionnementRepository);
    }

    @Test
    void retourne404LorsqueLeJournalNExistePas() {
        when(journalMouvementRepository.findById(99L)).thenReturn(Optional.empty());

        ResponseStatusException exception = assertThrows(
                ResponseStatusException.class,
                () -> inventaireService.getInventaireLignes(99L));

        assertEquals(HttpStatus.NOT_FOUND, exception.getStatusCode());
    }

    @Test
    void retourne400LorsqueLeJournalNEstPasUnInventaire() {
        JournalMouvement journal = creerJournalAvecType("ENTREE");
        when(journalMouvementRepository.findById(1L)).thenReturn(Optional.of(journal));

        ResponseStatusException exception = assertThrows(
                ResponseStatusException.class,
                () -> inventaireService.getInventaireLignes(1L));

        assertEquals(HttpStatus.BAD_REQUEST, exception.getStatusCode());
    }

    @Test
    void calculeLesEcartsNulNegatifEtPositif() {
        JournalMouvement journal = creerJournalAvecType("INVENTAIRE");

        // Comptages anciens : pas de photo du theorique, on utilise le stock actuel.
        ComptageInventaire comptageConforme = creerComptage(
                10L, "Coca-Cola", 100L, "A-01", "RACK-A", 1, 100, null);
        ComptageInventaire comptageManquant = creerComptage(
                11L, "Lait Candia", 101L, "A-02", "RACK-A", 1, 95, null);
        ComptageInventaire comptageSurplus = creerComptage(
                12L, "Eau Vive", 102L, "A-03", "RACK-A", 1, 108, null);

        when(journalMouvementRepository.findById(1L)).thenReturn(Optional.of(journal));
        when(comptageInventaireRepository.findAllByDetailJournalJournalMouvementId(1L))
                .thenReturn(List.of(comptageConforme, comptageManquant, comptageSurplus));

        when(stockRepository.trouverQuantiteTheorique(10L, 100L)).thenReturn(100);
        when(stockRepository.trouverQuantiteTheorique(11L, 101L)).thenReturn(100);
        when(stockRepository.trouverQuantiteTheorique(12L, 102L)).thenReturn(100);

        List<LigneControleInventaireResponse> lignes = inventaireService.getInventaireLignes(1L);

        assertEquals(3, lignes.size());
        assertEquals(0L, lignes.get(0).ecart());
        assertEquals(-5L, lignes.get(1).ecart());
        assertEquals(8L, lignes.get(2).ecart());

        assertEquals("Coca-Cola", lignes.get(0).nomArticle());
        assertEquals("A-01", lignes.get(0).nomEmplacement());
        assertEquals(100, lignes.get(0).quantiteTheorique());
        assertEquals(100, lignes.get(0).quanantiteComptee());
        // L'operateur est facultatif en base : une ligne sans operateur ne fait pas planter.
        assertNull(lignes.get(0).user());
        assertNull(lignes.get(0).userId());

        verify(comptageInventaireRepository)
                .findAllByDetailJournalJournalMouvementId(1L);
    }

    @Test
    void l_ecart_se_calcule_sur_le_stock_fige_au_comptage_pas_sur_le_stock_actuel() {
        JournalMouvement journal = creerJournalAvecType("INVENTAIRE");

        // Le logiciel croyait 50 au comptage ; l'operateur a compte 47 (manque de 3).
        // Depuis, une sortie de 5 a ramene le stock actuel a 45.
        ComptageInventaire comptage = creerComptage(
                10L, "Coca-Cola", 100L, "A-01", "RACK-A", 1, 47, 50);

        when(journalMouvementRepository.findById(1L)).thenReturn(Optional.of(journal));
        when(comptageInventaireRepository.findAllByDetailJournalJournalMouvementId(1L))
                .thenReturn(List.of(comptage));

        List<LigneControleInventaireResponse> lignes = inventaireService.getInventaireLignes(1L);

        assertEquals(50, lignes.get(0).quantiteTheorique());
        assertEquals(47, lignes.get(0).quanantiteComptee());
        // Compte - theorique : negatif = manque. Avec le stock actuel (45), on aurait trouve +2.
        assertEquals(-3L, lignes.get(0).ecart());
        verify(stockRepository, never()).trouverQuantiteTheorique(anyLong(), anyLong());
    }

    @Test
    void ajouteLesLotsAttendusMaisNonComptesDansUnEmplacementInventorie() {
        JournalMouvement journal = creerJournalAvecType("INVENTAIRE");
        LocalDate dlcA = LocalDate.of(2027, 3, 12);
        LocalDate dlcB = LocalDate.of(2027, 6, 1);

        // Le lot A est compte (47 sur 50) ; le lot B, attendu dans le meme emplacement, ne l'est pas.
        ComptageInventaire comptageLotA = creerComptage(
                10L, "Coca-Cola", 100L, "A-01", "RACK-A", 1, 47, 50);
        when(comptageLotA.getDlc()).thenReturn(dlcA);
        when(comptageLotA.getDlv()).thenReturn(dlcA.minusDays(10));
        when(comptageLotA.getDateComptage()).thenReturn(LocalDateTime.of(2026, 12, 1, 9, 0));

        when(journalMouvementRepository.findById(1L)).thenReturn(Optional.of(journal));
        when(comptageInventaireRepository.findAllByDetailJournalJournalMouvementId(1L))
                .thenReturn(List.of(comptageLotA));
        when(stockRepository.trouverLotsEmplacement(eq(100L), any(LocalDateTime.class))).thenReturn(List.of(
                lot(10L, "Coca-Cola", dlcA, dlcA.minusDays(10), 50),
                lot(10L, "Coca-Cola", dlcB, dlcB.minusDays(10), 20)));

        List<LigneControleInventaireResponse> lignes = inventaireService.getInventaireLignes(1L);

        assertEquals(2, lignes.size());
        assertEquals(-3L, lignes.get(0).ecart());
        assertEquals(dlcA, lignes.get(0).dlc());
        assertFalse(lignes.get(0).nonCompte());

        // Lot B : compte pour 0, l'ecart vaut tout le stock attendu.
        assertTrue(lignes.get(1).nonCompte());
        assertEquals(dlcB, lignes.get(1).dlc());
        assertEquals(20, lignes.get(1).quantiteTheorique());
        assertEquals(0, lignes.get(1).quanantiteComptee());
        assertEquals(-20L, lignes.get(1).ecart());
    }

    private static LotEmplacementProjection lot(
            Long articleId, String nomArticle, LocalDate dlc, LocalDate dlv, Integer quantite) {
        return new LotEmplacementProjection() {
            public Long getArticleId() {
                return articleId;
            }

            public String getNomArticle() {
                return nomArticle;
            }

            public LocalDate getDlc() {
                return dlc;
            }

            public LocalDate getDlv() {
                return dlv;
            }

            public Integer getQuantite() {
                return quantite;
            }
        };
    }

    private JournalMouvement creerJournalAvecType(String nomType) {
        JournalMouvement journal = mock(JournalMouvement.class);
        TypeMouvementJournal type = mock(TypeMouvementJournal.class);

        when(journal.getTypeMouvementJournal()).thenReturn(type);
        when(type.getNomTypeMouvement()).thenReturn(nomType);

        return journal;
    }

    private ComptageInventaire creerComptage(
            Long articleId,
            String nomArticle,
            Long emplacementId,
            String nomEmplacement,
            String nomRack,
            Integer numeroEtage,
            Integer quantiteComptee,
            Integer quantiteTheoriqueFigee) {

        ComptageInventaire comptage = mock(ComptageInventaire.class);
        when(comptage.getQuantiteTheorique()).thenReturn(quantiteTheoriqueFigee);
        DetailJournal detail = mock(DetailJournal.class);
        Article article = mock(Article.class);
        Emplacement emplacement = mock(Emplacement.class);
        Rack rack = mock(Rack.class);

        when(comptage.getDetailJournal()).thenReturn(detail);
        when(comptage.getEmplacement()).thenReturn(emplacement);
        when(comptage.getQuantiteComptee()).thenReturn(quantiteComptee);

        when(detail.getArticle()).thenReturn(article);
        when(article.getId()).thenReturn(articleId);
        when(article.getNomArticle()).thenReturn(nomArticle);

        when(emplacement.getId()).thenReturn(emplacementId);
        when(emplacement.getNomEmplacement()).thenReturn(nomEmplacement);
        when(emplacement.getNumeroEtage()).thenReturn(numeroEtage);
        when(emplacement.getRack()).thenReturn(rack);
        when(rack.getNomRack()).thenReturn(nomRack);

        return comptage;
    }
}
