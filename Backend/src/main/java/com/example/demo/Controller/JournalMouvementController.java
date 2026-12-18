package com.example.demo.Controller;

import java.util.List;

import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

import com.example.demo.dto.journal.DemandeModificationRequest;
import com.example.demo.dto.journal.DetailJournalResponse;
import com.example.demo.dto.inventaire.ComptageInventaireResponse;
import com.example.demo.dto.journal.JournalMouvementRequest;
import com.example.demo.dto.journal.JournalMouvementResponse;
import com.example.demo.dto.journal.ScanArticleRequest;
import com.example.demo.dto.inventaire.ScanInventaireRequest;
import com.example.demo.dto.journal.UpdateStatutJournalRequest;
import com.example.demo.dto.journal.BonResteResponse;
import com.example.demo.service.BonCommandePdfService;
import com.example.demo.service.BonEcartPdfService;
import com.example.demo.service.BonResteService;
import com.example.demo.service.JournalMouvementService;
import org.springframework.security.oauth2.jwt.Jwt;

@RestController
@RequestMapping("/journaux-mouvements")
public class JournalMouvementController {
    private final JournalMouvementService service;
    private final BonCommandePdfService bonCommandePdfService;
    private final BonResteService bonResteService;
    private final BonEcartPdfService bonEcartPdfService;

    public JournalMouvementController(
            JournalMouvementService service,
            BonCommandePdfService bonCommandePdfService,
            BonResteService bonResteService,
            BonEcartPdfService bonEcartPdfService) {
        this.service = service;
        this.bonCommandePdfService = bonCommandePdfService;
        this.bonResteService = bonResteService;
        this.bonEcartPdfService = bonEcartPdfService;
    }

    // [ENTREE 1] [INVENTAIRE 1] [SORTIE 1] Création du journal, au statut EN COURS.
    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    public JournalMouvementResponse create(@RequestBody JournalMouvementRequest request) {
        return service.create(request);
    }

    @GetMapping
    public List<JournalMouvementResponse> findAll() {
        return service.findAll();
    }

    @GetMapping("/{id}")
    public JournalMouvementResponse findById(@PathVariable Long id) {
        return service.findById(id);
    }

    @GetMapping("/detailJournal")
    public List<DetailJournalResponse> findAllDetailJournal() {
        return service.findAllDetailJournal();
    }

    @PutMapping("/{id}")
    public JournalMouvementResponse update(
            @PathVariable Long id, @RequestBody JournalMouvementRequest request) {
        return service.update(id, request);
    }

    @DeleteMapping("/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void delete(@PathVariable Long id) {
        service.delete(id);
    }

    @PutMapping("/{id}/statut")
    public JournalMouvementResponse changeStatutJournal(
            @PathVariable Long id,
            @RequestBody UpdateStatutJournalRequest request) {
        return service.updateStatutJournal(id, request.statutId());
    }

    // [ENTREE 4] [INVENTAIRE 6] Validation par l'admin (entrée) ou l'auditeur (inventaire).
    @PostMapping("/{id}/valider")
    public JournalMouvementResponse valider(@PathVariable Long id) {
        return service.valider(id);
    }

    @GetMapping("/participants/{participantId}")
    public JournalMouvementResponse getAllJournauxByParticipant(@PathVariable Long participantId) {
        return service.findAllByParticipantsId(participantId);
    }

    // Le bon de reste cree a la validation de cette sortie (204 s'il n'y en a pas).
    @GetMapping("/{id}/bon-reste")
    public ResponseEntity<BonResteResponse> bonReste(@PathVariable Long id) {
        return bonResteService.trouverBonReste(id)
                .map(ResponseEntity::ok)
                .orElseGet(() -> ResponseEntity.noContent().build());
    }

    // Bon de commande en PDF : produits et quantites du journal de sortie.
    @GetMapping(value = "/{id}/bon.pdf", produces = MediaType.APPLICATION_PDF_VALUE)
    public ResponseEntity<byte[]> bonDeCommande(@PathVariable Long id) {
        byte[] pdf = bonCommandePdfService.genererPdf(id);

        return ResponseEntity.ok()
                .contentType(MediaType.APPLICATION_PDF)
                .header(HttpHeaders.CONTENT_DISPOSITION, "inline; filename=bon-commande-" + id + ".pdf")
                .contentLength(pdf.length)
                .body(pdf);
    }

    // Sortie : joint le bon de livraison envoye par /upload ({ "url": "uploads/..." }).
    // [SORTIE 5] L'admin joint le bon de livraison avant de valider la sortie.
    @PostMapping("/{id}/bon-livraison")
    public JournalMouvementResponse attacherBonLivraison(
            @PathVariable Long id, @RequestBody java.util.Map<String, String> corps) {
        return service.attacherBonLivraison(id, corps == null ? null : corps.get("url"));
    }

    // Entree : le corps liste les lots en ecart. Autres types : corps facultatif.
    // [ENTREE 4] L'admin signale un écart avec le bon fournisseur (statut MODIFIE).
    @PostMapping("/{id}/demander-modification")
    public JournalMouvementResponse demanderModification(
            @PathVariable Long id,
            @RequestBody(required = false) DemandeModificationRequest request) {
        return service.demanderModification(id, request);
    }

    // Bon d'ecart en PDF : lots d'une entree ou la quantite recue differe du bon fournisseur.
    @GetMapping(value = "/{id}/bon-ecart.pdf", produces = MediaType.APPLICATION_PDF_VALUE)
    public ResponseEntity<byte[]> bonEcart(@PathVariable Long id) {
        byte[] pdf = bonEcartPdfService.genererPdf(id);

        return ResponseEntity.ok()
                .contentType(MediaType.APPLICATION_PDF)
                .header(HttpHeaders.CONTENT_DISPOSITION, "inline; filename=bon-ecart-" + id + ".pdf")
                .contentLength(pdf.length)
                .body(pdf);
    }

    //scan entrée
    // [ENTREE 2] Réception : l'opérateur scanne un produit reçu (le stock ne change pas).
    @PostMapping("/{journalId}/scans")
    public DetailJournalResponse scan(
            @PathVariable Long journalId,
            @RequestBody ScanArticleRequest request, @AuthenticationPrincipal Jwt jwt) {
        String matricule = jwt.getSubject();
        return service.scanArticle(journalId, request,matricule);
    }


    //scan inventaire
    // [INVENTAIRE 3] L'inventoriste compte un lot ; le stock théorique est figé au premier scan.
    @PostMapping("/{journalId}/inventaire/scans")
    public ComptageInventaireResponse scanInventaire(
            @PathVariable Long journalId,
            @RequestBody ScanInventaireRequest request,
            @AuthenticationPrincipal Jwt jwt) {
        String matricule = jwt.getSubject();
        return service.scanArticleInventaire(journalId, request, matricule);
    }

}
