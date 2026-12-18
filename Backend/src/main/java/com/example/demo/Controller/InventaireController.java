package com.example.demo.Controller;

import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

import com.example.demo.dto.inventaire.AjustementInventaireRequest;
import com.example.demo.dto.inventaire.AjustementInventaireResponse;
import com.example.demo.dto.inventaire.ControleInventaireResponse;
import com.example.demo.service.AjustementInventaireService;
import com.example.demo.service.InventaireService;
import com.example.demo.service.RapportInventaireService;

@RestController
@RequestMapping("/inventaire")
public class InventaireController {
    private final InventaireService inventaireService;
    private final RapportInventaireService rapportInventaireService;
    private final AjustementInventaireService ajustementInventaireService;

    public InventaireController(InventaireService inventaireService, RapportInventaireService rapportInventaireService,
            AjustementInventaireService ajustementInventaireService) {
        this.inventaireService = inventaireService;
        this.rapportInventaireService = rapportInventaireService;
        this.ajustementInventaireService = ajustementInventaireService;
    }

    // Reajuste le stock d'apres les ecarts d'un inventaire valide, puis le cloture.
    // POST : reserve a l'administrateur (SecurityConfig).
    // [INVENTAIRE 7] Réajustement : c'est ici que le stock est corrigé, puis le journal est CLOTURE.
    @PostMapping("/{id}/ajuster")
    public AjustementInventaireResponse ajuster(
            @PathVariable Long id,
            @RequestBody(required = false) AjustementInventaireRequest request,
            @AuthenticationPrincipal Jwt jwt) {
        return ajustementInventaireService.ajuster(id, request, jwt.getSubject());
    }


    //inventaire d'un journal
    // [INVENTAIRE 5] Contrôle des écarts : quantité comptée moins stock théorique.
    @GetMapping("/{id}")
    public ControleInventaireResponse inventaire(@PathVariable Long id) {
        System.out.println("id: " + id);
        return inventaireService.constructInventaire(id);
    }


    @GetMapping(value = "/{id}/rapport.pdf", produces = MediaType.APPLICATION_PDF_VALUE)
    public ResponseEntity<byte[]> genererRapportInventaire(@PathVariable Long id) {
        byte[] pdf = rapportInventaireService.genererPdf(id);

        return ResponseEntity.ok()
                .contentType(MediaType.APPLICATION_PDF)
                .header(
                        HttpHeaders.CONTENT_DISPOSITION,
                        "inline; filename=rapport-inventaire-" + id + ".pdf")
                .contentLength(pdf.length)
                .body(pdf);
    }
}
