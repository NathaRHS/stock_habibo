package com.example.demo.Controller;

import java.util.Map;

import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import com.example.demo.dto.document.PageDocumentsResponse;
import com.example.demo.service.DocumentService;

// Page « Documents » : pieces jointes et PDF, regroupes par utilite.
@RestController
@RequestMapping("/documents")
public class DocumentController {

    private final DocumentService documentService;

    public DocumentController(DocumentService documentService) {
        this.documentService = documentService;
    }

    @GetMapping("/compteurs")
    public Map<String, Long> compteurs() {
        return documentService.compter();
    }

    @GetMapping
    public PageDocumentsResponse lister(
            @RequestParam String categorie,
            @RequestParam(required = false) String recherche,
            @RequestParam(defaultValue = "0") int page,
            @RequestParam(defaultValue = "20") int taille) {
        return documentService.lister(categorie, recherche, page, taille);
    }
}
