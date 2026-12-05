package com.example.demo.projection;

/** Un comptage d'inventaire avec le stock que le logiciel attendait a ce moment. */
public interface ComptageEcartProjection {

    Long getEmplacementId();

    Integer getQuantiteComptee();

    Integer getQuantiteTheorique();
}
