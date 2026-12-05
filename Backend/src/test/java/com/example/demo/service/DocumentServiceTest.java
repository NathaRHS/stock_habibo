package com.example.demo.service;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.util.Map;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.data.jpa.test.autoconfigure.DataJpaTest;
import org.springframework.context.annotation.Import;
import org.springframework.web.server.ResponseStatusException;

import com.example.demo.dto.document.PageDocumentsResponse;
import com.example.demo.entity.JournalMouvement;
import com.example.demo.entity.Societe;
import com.example.demo.entity.StatutJournalMouvement;
import com.example.demo.entity.TypeMouvementJournal;
import com.example.demo.repository.JournalMouvementRepository;
import com.example.demo.repository.SocieteRepository;
import com.example.demo.repository.StatutJournalMouvementRepository;
import com.example.demo.repository.TypeMouvementJournalRepository;

/**
 * Page « Documents » : chaque journal tombe dans la bonne categorie, la
 * pagination et la recherche fonctionnent.
 */
@DataJpaTest(properties = {
        "spring.jpa.database-platform=org.hibernate.dialect.H2Dialect",
        "spring.jpa.hibernate.ddl-auto=create-drop",
        "spring.jpa.show-sql=false"
})
@Import(DocumentService.class)
class DocumentServiceTest {

    @Autowired
    private DocumentService documentService;

    @Autowired
    private JournalMouvementRepository journalRepository;

    @Autowired
    private StatutJournalMouvementRepository statutRepository;

    @Autowired
    private TypeMouvementJournalRepository typeRepository;

    @Autowired
    private SocieteRepository societeRepository;

    @BeforeEach
    void preparerDonnees() {
        StatutJournalMouvement statut = statutRepository.save(new StatutJournalMouvement("VALIDE"));
        TypeMouvementJournal entree = typeRepository.save(new TypeMouvementJournal("ENTREE", (short) 1));
        TypeMouvementJournal sortie = typeRepository.save(new TypeMouvementJournal("SORTIE", (short) -1));
        TypeMouvementJournal inventaire = typeRepository.save(new TypeMouvementJournal("INVENTAIRE", (short) 1));
        Societe fournisseur = societeRepository.save(new Societe("HB"));

        journalRepository.save(new JournalMouvement(fournisseur, "ENT-1", "uploads/bl-1.pdf", null, entree, statut));
        journalRepository.save(new JournalMouvement(fournisseur, "ENT-2", "uploads/bl-2.pdf", null, entree, statut));
        JournalMouvement sortieOrigine = new JournalMouvement(null, "SOR-1", "uploads/bc-1.pdf", "Client A", sortie, statut);
        sortieOrigine.setUrlBonLivraison("uploads/bl-signe.pdf");
        sortieOrigine = journalRepository.save(sortieOrigine);
        JournalMouvement reste = new JournalMouvement(null, "SOR-1-R1", null, "Client A", sortie, statut);
        reste.setJournalOrigine(sortieOrigine);
        journalRepository.save(reste);
        journalRepository.save(new JournalMouvement(null, "INV-1", null, null, inventaire, statut));
    }

    @Test
    void chaqueJournalEstRangeDansSaCategorie() {
        Map<String, Long> compteurs = documentService.compter();

        assertThat(compteurs).containsEntry("PIECE_ENTREE", 2L)
                .containsEntry("PIECE_SORTIE", 1L)
                .containsEntry("BON_LIVRAISON", 1L)
                .containsEntry("BON_COMMANDE", 1L)
                .containsEntry("BON_RESTE", 1L)
                .containsEntry("BON_ECART", 0L)
                .containsEntry("RAPPORT_INVENTAIRE", 1L);

        PageDocumentsResponse restes = documentService.lister("BON_RESTE", null, 0, 20);
        assertThat(restes.documents()).singleElement().satisfies(document -> {
            assertThat(document.reference()).isEqualTo("SOR-1-R1");
            assertThat(document.referenceOrigine()).isEqualTo("SOR-1");
            assertThat(document.lien()).endsWith("/bon.pdf");
        });

        // Le bon de livraison pointe sur son propre fichier, pas sur la piece jointe.
        assertThat(documentService.lister("BON_LIVRAISON", null, 0, 20).documents())
                .singleElement()
                .satisfies(document -> assertThat(document.lien()).isEqualTo("/uploads/bl-signe.pdf"));

        PageDocumentsResponse pieces = documentService.lister("PIECE_ENTREE", null, 0, 20);
        assertThat(pieces.documents()).allSatisfy(document -> {
            assertThat(document.tiers()).isEqualTo("HB");
            assertThat(document.lien()).startsWith("/uploads/bl-");
        });
    }

    @Test
    void laListeEstPagineeEtFiltrable() {
        PageDocumentsResponse premiere = documentService.lister("PIECE_ENTREE", null, 0, 1);
        assertThat(premiere.documents()).hasSize(1);
        assertThat(premiere.total()).isEqualTo(2);
        assertThat(premiere.suivante()).isTrue();
        // Plus recent d'abord.
        assertThat(premiere.documents().get(0).reference()).isEqualTo("ENT-2");

        PageDocumentsResponse seconde = documentService.lister("PIECE_ENTREE", null, 1, 1);
        assertThat(seconde.documents().get(0).reference()).isEqualTo("ENT-1");
        assertThat(seconde.suivante()).isFalse();

        assertThat(documentService.lister("PIECE_ENTREE", "ent-1", 0, 20).documents())
                .singleElement()
                .satisfies(document -> assertThat(document.reference()).isEqualTo("ENT-1"));
    }

    @Test
    void uneCategorieInconnueEstRefusee() {
        assertThatThrownBy(() -> documentService.lister("FACTURE", null, 0, 20))
                .isInstanceOf(ResponseStatusException.class);
    }
}
