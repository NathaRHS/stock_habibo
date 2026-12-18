package com.example.demo.Controller;

import java.time.LocalDate;
import java.util.List;

import org.springframework.format.annotation.DateTimeFormat;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.bind.annotation.ResponseStatus;

import com.example.demo.dto.stock.ActiviteEmplacementResponse;
import com.example.demo.dto.stock.CreerMouvementsStockRequest;
import com.example.demo.dto.stock.MouvementStockResponse;
import com.example.demo.dto.stock.PointMensuelResponse;
import com.example.demo.dto.stock.SyntheseMouvementsResponse;
import com.example.demo.service.MouvementStockService;

@RestController
@RequestMapping("/mouvementStock")
public class MouvementStockController {
    private final MouvementStockService mouvementStockService;

    public MouvementStockController(MouvementStockService mouvementStockService) {
        this.mouvementStockService = mouvementStockService;
    }

    @GetMapping
    public List<MouvementStockResponse> getMouvementStock() {
        return mouvementStockService.findAll();

    }

    // Totaux de l'accueil sur [debut, fin[ et sur la periode precedente de meme duree.
    // Format des dates : AAAA-MM-JJ.
    @GetMapping("/synthese")
    public SyntheseMouvementsResponse synthese(
            @RequestParam @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate debut,
            @RequestParam @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate fin) {
        return mouvementStockService.synthese(debut, fin);
    }

    // Pieces entrees et sorties des douze mois de l'annee demandee.
    @GetMapping("/serie-mensuelle")
    public List<PointMensuelResponse> serieMensuelle(@RequestParam int annee) {
        return mouvementStockService.serieMensuelle(annee);
    }

    @GetMapping("/entrees")
    public List<MouvementStockResponse> getAllEntry() {
        return mouvementStockService.getAllEntry();
    }

    // Liste de base de l'entrepot : solde initial et mouvements de la periode (31
    // jours au plus). Le stock, les variations et les totaux en sont deduits par
    // l'application. Format des dates : AAAA-MM-JJ ; sans parametre, le jour courant.
    @GetMapping("/activite")
    public List<ActiviteEmplacementResponse> activite(
            @RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate debut,
            @RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate fin) {
        return mouvementStockService.calculerActivite(debut, fin);
    }


    // validation de l'entrée
    // [ENTREE 6] Affectation aux emplacements : c'est ici que le stock augmente.
    @PostMapping("/{journalId}/entree-stock")
    @ResponseStatus(HttpStatus.CREATED)
    public List<MouvementStockResponse> entreeStock(
            @PathVariable Long journalId,
            @RequestBody CreerMouvementsStockRequest request,
            @AuthenticationPrincipal Jwt jwt) {

        String matricule = jwt.getSubject();
        return mouvementStockService.creerEntreeStock(journalId, request, matricule);
    }


    // [SORTIE 6] Validation de la sortie : c'est ici que le stock diminue.
    @PostMapping ("/validerSortie/{journalId}")
    public List<MouvementStockResponse> validerSortie(@PathVariable  Long journalId){
        return mouvementStockService.validerSortie(journalId);
    }

}
