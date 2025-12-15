/***********************************************************************
 CASO 1 – ESTRATEGIA DE SEGURIDAD (SCRIPT CORREGIDO)
***********************************************************************/

-------------------------------------------------
-- ADMIN / SYS / SYSTEM
-------------------------------------------------

-- Eliminar sinónimos públicos si existen
BEGIN EXECUTE IMMEDIATE 'DROP PUBLIC SYNONYM syn_libro';    EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP PUBLIC SYNONYM syn_prestamo'; EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP PUBLIC SYNONYM syn_alumno';   EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP PUBLIC SYNONYM syn_carrera';  EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP PUBLIC SYNONYM syn_ejemplar'; EXCEPTION WHEN OTHERS THEN NULL; END;
/

-- Eliminar roles si existen
BEGIN EXECUTE IMMEDIATE 'DROP ROLE PRY2205_ROL_P'; EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP ROLE PRY2205_ROL_D'; EXCEPTION WHEN OTHERS THEN NULL; END;
/

-- Eliminar usuarios si existen
BEGIN EXECUTE IMMEDIATE 'DROP USER PRY2205_USER2 CASCADE'; EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP USER PRY2205_USER1 CASCADE'; EXCEPTION WHEN OTHERS THEN NULL; END;
/

-------------------------------------------------
-- Creación de usuarios
-------------------------------------------------
CREATE USER PRY2205_USER1 IDENTIFIED BY "Contraseña.Fuerte1"
    DEFAULT TABLESPACE USERS
    TEMPORARY TABLESPACE TEMP
    QUOTA UNLIMITED ON USERS;

CREATE USER PRY2205_USER2 IDENTIFIED BY "Contraseña.Fuerte2"
    DEFAULT TABLESPACE USERS
    TEMPORARY TABLESPACE TEMP
    QUOTA UNLIMITED ON USERS;

-- Privilegio mínimo para conexión
GRANT CREATE SESSION TO PRY2205_USER1;
GRANT CREATE SESSION TO PRY2205_USER2;

-------------------------------------------------
-- Creación de roles
-------------------------------------------------
CREATE ROLE PRY2205_ROL_D;
CREATE ROLE PRY2205_ROL_P;

-------------------------------------------------
-- Privilegios asignados a los roles
-------------------------------------------------

-- Rol DESARROLLO / DUEÑO DEL ESQUEMA
GRANT CREATE TABLE          TO PRY2205_ROL_D;
GRANT CREATE VIEW           TO PRY2205_ROL_D;
GRANT CREATE SEQUENCE       TO PRY2205_ROL_D;
GRANT CREATE SYNONYM        TO PRY2205_ROL_D;
GRANT CREATE PUBLIC SYNONYM TO PRY2205_ROL_D;

-- Rol CONSULTA / PRUEBAS
GRANT CREATE TABLE    TO PRY2205_ROL_P;
GRANT CREATE SEQUENCE TO PRY2205_ROL_P;
GRANT CREATE TRIGGER  TO PRY2205_ROL_P;

-------------------------------------------------
-- Asignación de roles a usuarios
-------------------------------------------------
GRANT PRY2205_ROL_D TO PRY2205_USER1;
GRANT PRY2205_ROL_P TO PRY2205_USER2;

-------------------------------------------------
-- PRY2205_USER1
-------------------------------------------------

-- Creación de sinónimos públicos
CREATE PUBLIC SYNONYM syn_libro    FOR PRY2205_USER1.libro;
CREATE PUBLIC SYNONYM syn_prestamo FOR PRY2205_USER1.prestamo;
CREATE PUBLIC SYNONYM syn_alumno   FOR PRY2205_USER1.alumno;
CREATE PUBLIC SYNONYM syn_carrera  FOR PRY2205_USER1.carrera;
CREATE PUBLIC SYNONYM syn_ejemplar FOR PRY2205_USER1.ejemplar;

-------------------------------------------------
-- GRANT SELECT PROTEGIDOS
-------------------------------------------------

BEGIN
  EXECUTE IMMEDIATE 'GRANT SELECT ON PRY2205_USER1.libro TO PRY2205_ROL_P';
EXCEPTION WHEN OTHERS THEN NULL;
END;
/

BEGIN
  EXECUTE IMMEDIATE 'GRANT SELECT ON PRY2205_USER1.prestamo TO PRY2205_ROL_P';
EXCEPTION WHEN OTHERS THEN NULL;
END;
/

BEGIN
  EXECUTE IMMEDIATE 'GRANT SELECT ON PRY2205_USER1.alumno TO PRY2205_ROL_P';
EXCEPTION WHEN OTHERS THEN NULL;
END;
/

BEGIN
  EXECUTE IMMEDIATE 'GRANT SELECT ON PRY2205_USER1.carrera TO PRY2205_ROL_P';
EXCEPTION WHEN OTHERS THEN NULL;
END;
/

BEGIN
  EXECUTE IMMEDIATE 'GRANT SELECT ON PRY2205_USER1.ejemplar TO PRY2205_ROL_P';
EXCEPTION WHEN OTHERS THEN NULL;
END;
/


-------------------------------------------------
-- CASO 2 – CONTROL_STOCK_LIBROS
-------------------------------------------------
-------------------------------------------------
-- Eliminar la tabla si existe (re-ejecutable)
-------------------------------------------------
BEGIN
  EXECUTE IMMEDIATE 'DROP TABLE control_stock_libros PURGE';
EXCEPTION
  WHEN OTHERS THEN NULL;
END;
/
    -------------------------------------------------
    -- Crear la tabla derivada
    -------------------------------------------------

CREATE TABLE control_stock_libros AS
SELECT
    l.libroid,
    l.nombre_libro,
    
    -------------------------------------------------
    -- Total de ejemplares físicos por libro
    -------------------------------------------------
    
    COUNT(e.ejemplarid) AS total_ejemplares,

    -------------------------------------------------
    -- Ejemplares actualmente en préstamo
    -------------------------------------------------
    
    COUNT(
        CASE
            WHEN p.fecha_entrega IS NULL THEN 1
        END
    ) AS en_prestamo,

    -------------------------------------------------
    -- Ejemplares disponibles
    -------------------------------------------------
    
    COUNT(e.ejemplarid)
      - COUNT(
            CASE
                WHEN p.fecha_entrega IS NULL THEN 1
            END
        ) AS disponibles,

    -------------------------------------------------
    -- Porcentaje de préstamo (con 2 decimales) 
    -------------------------------------------------
    
    ROUND(
        COUNT(
            CASE
                WHEN p.fecha_entrega IS NULL THEN 1
            END
        )
        / NULLIF(COUNT(e.ejemplarid), 0) * 100
    , 2) AS porcentaje_prestamo,

    -------------------------------------------------
    -- Stock crítico:
    --  - 'S' si el porcentaje de préstamo es >= 50%
    --  - 'N' en caso contrario
    -------------------------------------------------
    CASE
        WHEN ROUND(
            COUNT(
                CASE
                    WHEN p.fecha_entrega IS NULL THEN 1
                END
            )
            / NULLIF(COUNT(e.ejemplarid), 0) * 100
        , 2) >= 50
        THEN 'S'
        ELSE 'N'
    END AS stock_critico

FROM libro l
JOIN ejemplar e
  ON e.libroid = l.libroid
LEFT JOIN prestamo p
  ON p.libroid    = e.libroid
 AND p.ejemplarid = e.ejemplarid

GROUP BY
    l.libroid,
    l.nombre_libro;

-------------------------------------------------
-- Consulta de validación
-------------------------------------------------
SELECT
    libroid,
    nombre_libro,
    total_ejemplares,
    en_prestamo,
    disponibles,
    porcentaje_prestamo,
    stock_critico
FROM control_stock_libros
ORDER BY porcentaje_prestamo DESC;

/***********************************************************************
 CASO 3 – MULTAS Y OPTIMIZACIÓN
***********************************************************************/

---------------------------------------------------
-- CASO 3.1 – VISTA DETALLE DE MULTAS
---------------------------------------------------

CREATE OR REPLACE VIEW vw_detalle_multas AS
SELECT
    p.prestamoid                                              AS id_prestamo,

    ---------------------------------------------------
    -- Nombre completo del alumno
    ---------------------------------------------------
    INITCAP(a.nombre || ' ' || a.apaterno || ' ' || a.amaterno)
                                                              AS nombre_alumno,
    
    ---------------------------------------------------
    -- Carrera
    ---------------------------------------------------
    
    c.descripcion                                             AS nombre_carrera,
    
    ---------------------------------------------------
    -- Libro
    ---------------------------------------------------
    
    l.libroid                                                 AS id_libro,
    l.nombre_libro                                            AS nombre_libro,

    ---------------------------------------------------
    -- Fechas con formato
    ---------------------------------------------------
    
    TO_CHAR(p.fecha_termino, 'DD/MM/YYYY')                    AS fecha_termino,
    TO_CHAR(p.fecha_entrega, 'DD/MM/YYYY')                    AS fecha_entrega,
    
    ---------------------------------------------------
    -- Días de atraso
    ---------------------------------------------------
    
    GREATEST(
        TRUNC(p.fecha_entrega) - TRUNC(p.fecha_termino),
        0
    )                                                          AS dias_atraso,
    
    ---------------------------------------------------
    -- Multa base
    ---------------------------------------------------
    
    TO_CHAR(
        ROUND(
            GREATEST(
                TRUNC(p.fecha_entrega) - TRUNC(p.fecha_termino),
                0
            ) * (l.precio * 0.03)
        ),
        '$999G999G999'
    )                                                          AS multa_base,

    ---------------------------------------------------
    -- Porcentaje de rebaja según carrera
    ---------------------------------------------------
    
    TO_CHAR(
        NVL(rm.porc_rebaja_multa, 0),
        '990'
    ) || '%'                                                   AS porcentaje_rebaja,

    ---------------------------------------------------
    -- Multa final con rebaja aplicada
    ---------------------------------------------------
    
    TO_CHAR(
        ROUND(
            ROUND(
                GREATEST(
                    TRUNC(p.fecha_entrega) - TRUNC(p.fecha_termino),
                    0
                ) * (l.precio * 0.03)
            )
            * (1 - NVL(rm.porc_rebaja_multa, 0) / 100)
        ),
        '$999G999G999'
    )                                                          AS multa_final

FROM prestamo p
JOIN alumno a
  ON a.alumnoid = p.alumnoid
JOIN carrera c
  ON c.carreraid = a.carreraid
JOIN libro l
  ON l.libroid = p.libroid
LEFT JOIN rebaja_multa rm
  ON rm.carreraid = c.carreraid

WHERE
    p.fecha_entrega IS NOT NULL
    AND p.fecha_entrega > p.fecha_termino;

---------------------------------------------------
-- CONSULTA DE VALIDACIÓN (NO VA DENTRO DE LA VISTA)
---------------------------------------------------

SELECT *
FROM vw_detalle_multas
ORDER BY fecha_entrega DESC;

---------------------------------------------------
-- CASO 3.2 – OPTIMIZACIÓN DE CONSULTA (ÍNDICES)
---------------------------------------------------

-- Índice para acelerar filtros por fecha de entrega
CREATE INDEX idx_prestamo_fecha_entrega
ON prestamo (fecha_entrega);

-- Índice para optimizar JOIN con alumno
CREATE INDEX idx_prestamo_alumno
ON prestamo (alumnoid);

-- Índice para optimizar JOIN con libro
CREATE INDEX idx_prestamo_libro
ON prestamo (libroid);

---------------------------------------------------
-- ANÁLISIS DEL PLAN DE EJECUCIÓN
---------------------------------------------------

EXPLAIN PLAN FOR
SELECT *
FROM vw_detalle_multas
WHERE dias_atraso > 0;

SELECT *
FROM TABLE(DBMS_XPLAN.DISPLAY);
