package com.example.demo.config;

import org.springframework.boot.ApplicationArguments;
import org.springframework.boot.ApplicationRunner;
import org.springframework.stereotype.Component;

import com.example.demo.entity.TypeMouvementStock;
import com.example.demo.repository.TypeMouvementStockRepository;

/**
 * Au demarrage, cree les deux types de mouvement du reajustement d'inventaire
 * s'ils manquent. Rejouable : un type deja present n'est jamais duplique.
 */
@Component
public class InitialiseurTypesAjustement implements ApplicationRunner {

    public static final String AJUSTEMENT_POSITIF = "AJUSTEMENT_POSITIF";
    public static final String AJUSTEMENT_NEGATIF = "AJUSTEMENT_NEGATIF";

    private final TypeMouvementStockRepository typeRepository;

    public InitialiseurTypesAjustement(TypeMouvementStockRepository typeRepository) {
        this.typeRepository = typeRepository;
    }

    @Override
    public void run(ApplicationArguments args) {
        creerSiAbsent(AJUSTEMENT_POSITIF, (short) 1);
        creerSiAbsent(AJUSTEMENT_NEGATIF, (short) -1);
    }

    private void creerSiAbsent(String nom, short sens) {
        if (typeRepository.findByNomTypeMouvement(nom).isEmpty()) {
            typeRepository.save(new TypeMouvementStock(nom, sens));
        }
    }
}
