package com.example.demo.Controller;

import java.util.List;

import org.springframework.stereotype.Controller;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

import com.example.demo.service.*;
import com.example.demo.dto.commande.AjoutCommandeRequest;
import com.example.demo.dto.commande.CommandeCreateRequest;
import com.example.demo.dto.commande.CommandeResponseAll;
import com.example.demo.dto.picking.MeilleurEmplacementResponse;
import com.example.demo.dto.stock.PrelevementResponse;

@RestController
@RequestMapping("/commande")
public class CommandeController {

    public final CommandeService commandeService;

    public CommandeController(CommandeService commandeService) {
        this.commandeService = commandeService;
    }

    @GetMapping("/{id}")
    public CommandeResponseAll getAll(@PathVariable Long id) {
        return commandeService.getAll(id);
    }

    // [SORTIE 2] Enregistrement de la liste de commande (articles et quantités).
    @PostMapping("/insertAllCommande/{idJournal}")
    public CommandeResponseAll insertAllCommande(@RequestBody List<CommandeCreateRequest> commandes,
            @PathVariable Long idJournal) {
        return commandeService.InsertAllCommande(commandes, idJournal);
    }

    @GetMapping("/proposerEmplacement/{idCommande}")
    public List<MeilleurEmplacementResponse> proposerEmplacement(
            @PathVariable Long idCommande) {
        return commandeService.proposerEmplacement(idCommande);
    }

    @PostMapping("/savePrelevement")
    public PrelevementResponse savePrelevement(@RequestBody AjoutCommandeRequest ajoutCommandeRequest) {
        return commandeService.UpdateCommandeAndDetailJournal(ajoutCommandeRequest);

    }

}
