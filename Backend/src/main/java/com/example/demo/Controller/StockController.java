package com.example.demo.Controller;

import java.util.List;

import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

import com.example.demo.dto.article.FicheProduitResponseDto;
import com.example.demo.dto.stock.LotEmplacementResponse;
import com.example.demo.dto.stock.StockParEmplacementResponse;
import com.example.demo.service.StockService;

@RestController
@RequestMapping("/stocks")
public class StockController {
    private final StockService stockService;

    public StockController(StockService stockService) {
        this.stockService = stockService;
    }

    @GetMapping("/emplacements")
    public List<StockParEmplacementResponse> showAllStocksParEmplacement() {
        return stockService.getAllStocksParEmplacement();
    }

    //propose les lots présents dans un emplacements
    // [INVENTAIRE 2] Lots présents dans l'emplacement choisi par l'inventoriste.
    @GetMapping("/emplacements/{emplacementId}/lots")
    public List<LotEmplacementResponse> lotsEmplacement(@PathVariable Long emplacementId) {
        return stockService.getLotsEmplacement(emplacementId);
    }

    @GetMapping ("/fiche-produit/{id}")
    public FicheProduitResponseDto getFicheProduit(@PathVariable Long id ){
        return  stockService.getFicheProduit(id);
    }

    

    @GetMapping("/articles/{articleId}/emplacements")
    public List<StockParEmplacementResponse> showStocksParEmplacementByArticleId(
            @PathVariable Long articleId) {
        return stockService.getStocksParEmplacementByArticleId(articleId);
    }
}
