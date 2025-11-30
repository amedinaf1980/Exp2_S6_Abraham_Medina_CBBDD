-- **********************************************************************************************************************************
-- **********************************************************************************************
-- CASO 1 *********************************************

SELECT 
       P.ID_PROFESIONAL                                                 AS "ID",
       INITCAP(P.APPATERNO || ' ' || P.APMATERNO || ' ' || P.NOMBRE)   AS "PROFESIONAL",
       SUM(BANCA_CNT)                                                   AS "NRO ASESORIAS BANCA",
       TO_CHAR(SUM(BANCA_MTO), 'L999G999G999G990')                      AS "MONTO_TOTAL_BANCA",
       SUM(RETAIL_CNT)                                                  AS "NRO ASESORIA RETAIL",
       TO_CHAR(SUM(RETAIL_MTO), 'L999G999G999G990')                     AS "MONTO_TOTAL_RETAIL",
       (SUM(BANCA_CNT) + SUM(RETAIL_CNT))                               AS "TOTAL ASESORIAS",
       TO_CHAR((SUM(BANCA_MTO) + SUM(RETAIL_MTO)),'L999G999G999G990')   AS "TOTAL HONORARIOS"
FROM (
        -- Agrupo las asesorías del sector banca
        SELECT 
               A.ID_PROFESIONAL,
               COUNT(*)                     AS BANCA_CNT,
               SUM(A.HONORARIO)             AS BANCA_MTO,
               0                            AS RETAIL_CNT,
               0                            AS RETAIL_MTO
        FROM ASESORIA A
        JOIN EMPRESA E
             ON A.COD_EMPRESA = E.COD_EMPRESA
        WHERE E.COD_SECTOR = 3
        GROUP BY A.ID_PROFESIONAL

        UNION ALL

        -- Agrupo las asesorías del sector retail
        SELECT 
               A.ID_PROFESIONAL,
               0                            AS BANCA_CNT,
               0                            AS BANCA_MTO,
               COUNT(*)                     AS RETAIL_CNT,
               SUM(A.HONORARIO)             AS RETAIL_MTO
        FROM ASESORIA A
        JOIN EMPRESA E
             ON A.COD_EMPRESA = E.COD_EMPRESA
        WHERE E.COD_SECTOR = 4
        GROUP BY A.ID_PROFESIONAL
) T
-- Uno con la tabla profesional para obtener los datos personales
JOIN PROFESIONAL P
     ON P.ID_PROFESIONAL = T.ID_PROFESIONAL
GROUP BY
       P.ID_PROFESIONAL,
       P.APPATERNO || ' ' || P.APMATERNO || ' ' || P.NOMBRE
HAVING 
       -- Solo muestro profesionales con asesorías tanto en banca como retail
       SUM(BANCA_CNT)  > 0
       AND 
       SUM(RETAIL_CNT) > 0
ORDER BY 
       P.ID_PROFESIONAL ASC;



-- **********************************************************************************************************************************
-- **********************************************************************************************
-- CASO 2 *********************************************

-- Elimino la tabla previa del reporte mensual
DROP TABLE REPORTE_MES CASCADE CONSTRAINTS;

-- Creo la tabla donde almacenaré el reporte del mes
CREATE TABLE REPORTE_MES (
    ID_PROF                 NUMBER(10)      NOT NULL,
    NOMBRE_COMPLETO         VARCHAR2(50)    NOT NULL,
    NOMBRE_PROFESION        VARCHAR2(25)    NOT NULL,
    NOM_COMUNA              VARCHAR2(50)    NOT NULL,
    NRO_ASESORIAS           NUMBER(5)       NOT NULL,
    MONTO_TOTAL_HONORARIOS  NUMBER(12,2)    NOT NULL,
    PROMEDIO_HONORARIO      NUMBER(12,2)    NOT NULL,
    HONORARIO_MINIMO        NUMBER(12,2)    NOT NULL,
    HONORARIO_MAXIMO        NUMBER(12,2)    NOT NULL
);

-- Inserto los datos del reporte correspondiente a abril 2024
INSERT INTO REPORTE_MES (
    ID_PROF,
    NOMBRE_COMPLETO,
    NOMBRE_PROFESION,
    NOM_COMUNA,
    NRO_ASESORIAS,
    MONTO_TOTAL_HONORARIOS,
    PROMEDIO_HONORARIO,
    HONORARIO_MINIMO,
    HONORARIO_MAXIMO
)
SELECT
       P.ID_PROFESIONAL                                               AS "ID_PROF",
       INITCAP(P.APPATERNO || ' ' || P.APMATERNO || ' ' || P.NOMBRE)  AS "NOMBRE_COMPLETO",
       INITCAP(PR.NOMBRE_PROFESION)                                    AS "NOMBRE_PROFESION",
       INITCAP(C.NOM_COMUNA)                                           AS "NOM_COMUNA",
       COUNT(*)                                                        AS "NRO_ASESORIAS",
       ROUND(SUM(A.HONORARIO), 0)                                      AS "MONTO_TOTAL_HONORARIOS",
       ROUND(NVL(AVG(A.HONORARIO), 0), 0)                              AS "PROMEDIO_HONORARIO",
       ROUND(MIN(A.HONORARIO), 0)                                      AS "HONORARIO_MINIMO",
       ROUND(MAX(A.HONORARIO), 0)                                      AS "HONORARIO_MAXIMO"
FROM ASESORIA A
-- Uno con tablas relacionadas para armar el reporte completo
JOIN PROFESIONAL P ON P.ID_PROFESIONAL = A.ID_PROFESIONAL
JOIN PROFESION PR ON PR.COD_PROFESION = P.COD_PROFESION
JOIN COMUNA C     ON C.COD_COMUNA     = P.COD_COMUNA
WHERE 
      -- Filtro asesorías dentro de abril 2024
                  EXTRACT(MONTH FROM A.FIN_ASESORIA) = 4
                  AND EXTRACT(YEAR FROM A.FIN_ASESORIA) = EXTRACT(YEAR FROM SYSDATE) - 1
GROUP BY
        P.ID_PROFESIONAL,
        P.APPATERNO || ' ' || P.APMATERNO || ' ' || P.NOMBRE,
        PR.NOMBRE_PROFESION,
        C.NOM_COMUNA
ORDER BY
        P.ID_PROFESIONAL ASC;

COMMIT;

-- Verifico contenido de la tabla creada
SELECT * FROM REPORTE_MES ORDER BY ID_PROF;



-- **********************************************************************************************************************************
-- **********************************************************************************************
-- CASO 3 *********************************************

-- Reporte de honorarios ANTES de actualizar sueldos
SELECT
       NVL(SUM(A.HONORARIO),0)                                 AS "HONORARIO",
       P.ID_PROFESIONAL                                        AS "ID_PROFESIONAL",
       P.NUMRUN_PROF                                           AS "NUMRUN_PROF",
       P.SUELDO                                                AS "SUELDO"
FROM PROFESIONAL P
JOIN ASESORIA A
       ON A.ID_PROFESIONAL = P.ID_PROFESIONAL
      -- Solo asesorías de marzo del año pasado
      AND EXTRACT(MONTH FROM A.FIN_ASESORIA) = 3
      AND EXTRACT(YEAR FROM A.FIN_ASESORIA) = EXTRACT(YEAR FROM SYSDATE) - 1
GROUP BY
       P.ID_PROFESIONAL,
       P.NUMRUN_PROF,
       P.APPATERNO || ' ' || P.APMATERNO || ' ' || P.NOMBRE,
       P.SUELDO
ORDER BY
       P.ID_PROFESIONAL;

-- Actualización del sueldo según los honorarios acumulados en marzo del año pasado
UPDATE PROFESIONAL P
SET P.SUELDO =
    P.SUELDO * (
        -- Si el total es menor a 1.000.000 → aumento 10%
        CASE 
            WHEN (
                SELECT NVL(SUM(A.HONORARIO),0)
                FROM ASESORIA A
                WHERE A.ID_PROFESIONAL = P.ID_PROFESIONAL
                  AND EXTRACT(MONTH FROM A.FIN_ASESORIA) = 3
                  AND EXTRACT(YEAR FROM A.FIN_ASESORIA) = EXTRACT(YEAR FROM SYSDATE) - 1
            ) < 1000000
            THEN 1.10

        -- Si el total es mayor o igual a 1.000.000 → aumento 15%
            WHEN (
                SELECT NVL(SUM(A.HONORARIO),0)
                FROM ASESORIA A
                WHERE A.ID_PROFESIONAL = P.ID_PROFESIONAL
                  AND EXTRACT(MONTH FROM A.FIN_ASESORIA) = 3
                  AND EXTRACT(YEAR FROM A.FIN_ASESORIA) = EXTRACT(YEAR FROM SYSDATE) - 1
            ) >= 1000000
            THEN 1.15
        END
    )
WHERE EXISTS (
    -- Solo aplica a quienes efectivamente tienen asesorías ese mes
    SELECT 1
    FROM ASESORIA A
    WHERE A.ID_PROFESIONAL = P.ID_PROFESIONAL
        AND EXTRACT(MONTH FROM A.FIN_ASESORIA) = 3
        AND EXTRACT(YEAR FROM A.FIN_ASESORIA) = EXTRACT(YEAR FROM SYSDATE) - 1

);
COMMIT;

-- Reporte de honorarios después de actualizar sueldos
SELECT
       SUM(A.HONORARIO)                                   AS "HONORARIO",
       P.ID_PROFESIONAL                                   AS "ID_PROFESIONAL",
       P.NUMRUN_PROF                                      AS "NUMRUN_PROF",
       P.SUELDO                                           AS "SUELDO"
FROM PROFESIONAL P
LEFT JOIN ASESORIA A 
       ON A.ID_PROFESIONAL = P.ID_PROFESIONAL
      AND EXTRACT(MONTH FROM A.FIN_ASESORIA) = 3
      AND EXTRACT(YEAR  FROM A.FIN_ASESORIA) = EXTRACT(YEAR FROM SYSDATE) - 1

GROUP BY
       P.ID_PROFESIONAL,
       P.NUMRUN_PROF,
       P.SUELDO
HAVING SUM(A.HONORARIO) > 0   -- Solo mostrar profesionales con asesorías
ORDER BY
       P.ID_PROFESIONAL;