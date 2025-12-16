/* =========================================================
   PRY2205 – Experiencia 3 – Semana 8
   Nombre: Benjamín Ramos
   Sección ADMIN / SYS (ejecutar en SYS/SYSTEM)
   ========================================================= */

-- 0) Confirmar contenedor y cambiar a la PDB
SHOW CON_NAME;
SHOW PDBS;

ALTER SESSION SET CONTAINER = XEPDB1;
SHOW CON_NAME;

-- 1) Eliminar usuarios si existen (a prueba de re-ejecución)
BEGIN
  EXECUTE IMMEDIATE 'DROP USER PRY2205_USER1 CASCADE';
EXCEPTION WHEN OTHERS THEN NULL;
END;
/

BEGIN
  EXECUTE IMMEDIATE 'DROP USER PRY2205_USER2 CASCADE';
EXCEPTION WHEN OTHERS THEN NULL;
END;
/

-- 2) Crear usuarios
CREATE USER PRY2205_USER1 IDENTIFIED BY duoc2025;
CREATE USER PRY2205_USER2 IDENTIFIED BY duoc2025;

-- 3) Permiso mínimo de conexión
GRANT CREATE SESSION TO PRY2205_USER1;
GRANT CREATE SESSION TO PRY2205_USER2;

-- 4) Crear roles (a prueba de re-ejecución)
BEGIN
  EXECUTE IMMEDIATE 'DROP ROLE PRY2205_ROL_D';
EXCEPTION WHEN OTHERS THEN NULL;
END;
/

BEGIN
  EXECUTE IMMEDIATE 'DROP ROLE PRY2205_ROL_P';
EXCEPTION WHEN OTHERS THEN NULL;
END;
/

CREATE ROLE PRY2205_ROL_D;
CREATE ROLE PRY2205_ROL_P;

GRANT PRY2205_ROL_D TO PRY2205_USER1;
GRANT PRY2205_ROL_P TO PRY2205_USER2;

-- 5) Privilegios mínimos para USER1 (esquema + vista + índices/sinónimos)
GRANT CREATE TABLE, CREATE VIEW, CREATE SEQUENCE, CREATE PROCEDURE, CREATE TRIGGER TO PRY2205_USER1;
GRANT CREATE PUBLIC SYNONYM, CREATE SYNONYM TO PRY2205_USER1;

-- 6) Privilegios mínimos para USER2 (tabla + secuencia del Caso 2)
GRANT CREATE TABLE, CREATE SEQUENCE TO PRY2205_USER2;

-- 7) Tablespace / cuotas (evita ORA-01950)
ALTER USER PRY2205_USER1 DEFAULT TABLESPACE USERS TEMPORARY TABLESPACE TEMP;
ALTER USER PRY2205_USER2 DEFAULT TABLESPACE USERS TEMPORARY TABLESPACE TEMP;

ALTER USER PRY2205_USER1 QUOTA UNLIMITED ON USERS;
ALTER USER PRY2205_USER2 QUOTA UNLIMITED ON USERS;


/* =========================================================
   PRY2205 – Experiencia 3 – Semana 8 (Forma C)
   Usuario: PRY2205_USER1
   Contenido:
   - CASO 1: Sinónimos públicos + GRANT mínimos para USER2
   - CASO 3: Sinónimos privados + Vista VW_DETALLE_MULTAS + Plan + Índices
   ========================================================= */

-- (Opcional) Verificación de entorno
SHOW CON_NAME;

-- (Opcional) Verificar que existan tablas (deberían ser 14)
SELECT table_name
FROM user_tables
ORDER BY table_name;

/* =========================================================
   CASO 1: Sinónimos públicos (nombres alternativos)
   ========================================================= */

-- Sinónimos públicos usados por USER2 (Caso 2)
CREATE OR REPLACE PUBLIC SYNONYM SYN_LIBRO     FOR PRY2205_USER1.LIBRO;
CREATE OR REPLACE PUBLIC SYNONYM SYN_EJEMPLAR  FOR PRY2205_USER1.EJEMPLAR;
CREATE OR REPLACE PUBLIC SYNONYM SYN_PRESTAMO  FOR PRY2205_USER1.PRESTAMO;
CREATE OR REPLACE PUBLIC SYNONYM SYN_EMPLEADO  FOR PRY2205_USER1.EMPLEADO;

-- (Opcional) otros sinónimos públicos
CREATE OR REPLACE PUBLIC SYNONYM SYN_ALUMNO              FOR PRY2205_USER1.ALUMNO;
CREATE OR REPLACE PUBLIC SYNONYM SYN_CARRERA             FOR PRY2205_USER1.CARRERA;
CREATE OR REPLACE PUBLIC SYNONYM SYN_REBAJA_MULTA         FOR PRY2205_USER1.REBAJA_MULTA;
CREATE OR REPLACE PUBLIC SYNONYM SYN_VALOR_MULTA_PRESTAMO FOR PRY2205_USER1.VALOR_MULTA_PRESTAMO;

-- GRANT mínimos para que USER2 (rol PRY2205_ROL_P) consulte SOLO lo necesario (Caso 2)
GRANT SELECT ON PRY2205_USER1.LIBRO    TO PRY2205_ROL_P;
GRANT SELECT ON PRY2205_USER1.EJEMPLAR TO PRY2205_ROL_P;
GRANT SELECT ON PRY2205_USER1.PRESTAMO TO PRY2205_ROL_P;
GRANT SELECT ON PRY2205_USER1.EMPLEADO TO PRY2205_ROL_P;

/* =========================================================
   CASO 3: Vista VW_DETALLE_MULTAS
   (usa sinónimos privados dentro de USER1)
   ========================================================= */

-- Sinónimos privados (para cumplir “usar sinónimos” en la vista)
CREATE OR REPLACE SYNONYM syn_prestamo             FOR prestamo;
CREATE OR REPLACE SYNONYM syn_alumno               FOR alumno;
CREATE OR REPLACE SYNONYM syn_carrera              FOR carrera;
CREATE OR REPLACE SYNONYM syn_libro                FOR libro;
CREATE OR REPLACE SYNONYM syn_rebaja_multa          FOR rebaja_multa;
CREATE OR REPLACE SYNONYM syn_valor_multa_prestamo  FOR valor_multa_prestamo;

-- (Opcional) checks rápidos
-- SELECT COUNT(*) FROM syn_prestamo;
-- SELECT COUNT(*) FROM syn_valor_multa_prestamo;
-- SELECT COUNT(*) FROM syn_rebaja_multa;

-- Crear vista final (LA BUENA, única)
CREATE OR REPLACE VIEW vw_detalle_multas AS
SELECT
    p.prestamoid                                           AS id_prestamo,
    a.nombre || ' ' || a.apaterno || ' ' || a.amaterno      AS alumno,
    c.descripcion                                           AS carrera,
    l.libroid                                               AS id_libro,
    TO_CHAR(l.precio, '$99G999G999')                        AS precio_libro,
    TO_CHAR(p.fecha_termino, 'DD/MM/RR')                    AS fecha_termino,
    TO_CHAR(p.fecha_entrega, 'DD/MM/RR')                    AS fecha_entrega,
    (p.fecha_entrega - p.fecha_termino)                     AS dias_atraso,

    -- Multa exigida: 3% del precio por día de atraso
    TO_CHAR(
      ROUND(l.precio * 0.03 * (p.fecha_entrega - p.fecha_termino)),
      '$99G999G999'
    ) AS multa_calculada,

    -- Valor de cobro por tramo (VALOR_MULTA_PRESTAMO)
    TO_CHAR(v.valor_multa, '$99G999G999')                   AS valor_cobro_tramo,

    NVL(r.porc_rebaja_multa, 0)                             AS porc_rebaja,

    -- Multa final con rebaja aplicada
    TO_CHAR(
      ROUND(
        (l.precio * 0.03 * (p.fecha_entrega - p.fecha_termino))
        * (1 - NVL(r.porc_rebaja_multa,0)/100)
      ),
      '$99G999G999'
    ) AS multa_final

FROM syn_prestamo p
JOIN syn_alumno a
  ON a.alumnoid = p.alumnoid
JOIN syn_carrera c
  ON c.carreraid = a.carreraid
JOIN syn_libro l
  ON l.libroid = p.libroid
LEFT JOIN syn_rebaja_multa r
  ON r.carreraid = c.carreraid
JOIN syn_valor_multa_prestamo v
  ON (p.fecha_entrega - p.fecha_termino) BETWEEN v.cant_dias_ini AND v.cant_dias_ter

WHERE p.fecha_entrega IS NOT NULL
  AND p.fecha_entrega > p.fecha_termino
  AND p.fecha_termino >= ADD_MONTHS(TRUNC(SYSDATE,'YYYY'), -24)
  AND p.fecha_termino <  ADD_MONTHS(TRUNC(SYSDATE,'YYYY'), -12)

ORDER BY p.fecha_entrega DESC;

-- Verificación
SELECT COUNT(*) FROM vw_detalle_multas;
SELECT * FROM vw_detalle_multas FETCH FIRST 10 ROWS ONLY;

-- Plan (si lo pide la pauta)
EXPLAIN PLAN FOR
SELECT * FROM vw_detalle_multas;

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY);

/* =========================================================
   CASO 3: Índices (evitar duplicados)
   ========================================================= */

-- Si ya existen, puedes comentar estos CREATE para evitar ORA-00955
CREATE INDEX idx_prestamo_alumno  ON prestamo(alumnoid);
CREATE INDEX idx_prestamo_libro   ON prestamo(libroid);
CREATE INDEX idx_prestamo_fechas  ON prestamo(fecha_termino, fecha_entrega);
CREATE INDEX idx_alumno_carrera   ON alumno(carreraid);

-- NO crear: carreraid en rebaja_multa ya está indexado (te dio ORA-01408)
-- CREATE INDEX idx_rebaja_carrera ON rebaja_multa(carreraid);

CREATE INDEX idx_valmulta_tramo   ON valor_multa_prestamo(cant_dias_ini, cant_dias_ter);

-- Plan después (si lo pide la pauta)
EXPLAIN PLAN FOR
SELECT * FROM vw_detalle_multas;

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY);

-- Verificación final
SELECT COUNT(*) FROM vw_detalle_multas;

/* =========================================================
   PRY2205 – Experiencia 3 – Semana 8 (Forma C)
   Usuario: PRY2205_USER2
   CASO 2: CONTROL_STOCK_LIBROS + SEQ_CONTROL_STOCK + poblamiento
   (usa SINÓNIMOS PÚBLICOS: SYN_LIBRO, SYN_EJEMPLAR, SYN_PRESTAMO, SYN_EMPLEADO)
   ========================================================= */

SHOW CON_NAME;

-- 1) Verificar acceso por sinónimos (debe funcionar)
SELECT COUNT(*) AS cant_libros   FROM syn_libro;
SELECT COUNT(*) AS cant_prestamo FROM syn_prestamo;
SELECT COUNT(*) AS cant_ejemplar FROM syn_ejemplar;
SELECT COUNT(*) AS cant_empleado FROM syn_empleado;

-- 2) Limpieza a prueba de re-ejecución
BEGIN
  EXECUTE IMMEDIATE 'DROP TABLE CONTROL_STOCK_LIBROS PURGE';
EXCEPTION WHEN OTHERS THEN NULL;
END;
/

BEGIN
  EXECUTE IMMEDIATE 'DROP SEQUENCE SEQ_CONTROL_STOCK';
EXCEPTION WHEN OTHERS THEN NULL;
END;
/

-- 3) Crear tabla + secuencia
CREATE TABLE CONTROL_STOCK_LIBROS (
  id_control         NUMBER(6)    NOT NULL,
  fecha_proceso      DATE         NOT NULL,
  libroid            NUMBER(5)     NOT NULL,
  nombre_libro       VARCHAR2(70)  NOT NULL,
  total_ejemplares   NUMBER(6)     NOT NULL,
  total_prestamos    NUMBER(6)     NOT NULL,
  stock_disponible   NUMBER(6)     NOT NULL,
  CONSTRAINT PK_CONTROL_STOCK_LIBROS PRIMARY KEY (id_control)
);

CREATE SEQUENCE SEQ_CONTROL_STOCK
START WITH 1 INCREMENT BY 1 NOCACHE NOCYCLE;

-- 4) Poblar (sin ORDER BY en INSERT para evitar ORA-02287)
INSERT INTO control_stock_libros
(
  id_control,
  fecha_proceso,
  libroid,
  nombre_libro,
  total_ejemplares,
  total_prestamos,
  stock_disponible
)
SELECT
  seq_control_stock.NEXTVAL                 AS id_control,
  TRUNC(SYSDATE)                            AS fecha_proceso,
  q.libroid,
  q.nombre_libro,
  q.total_ejemplares,
  q.total_prestamos,
  (q.total_ejemplares - q.total_prestamos)  AS stock_disponible
FROM (
  SELECT
    l.libroid,
    l.nombre_libro,
    COUNT(ej.ejemplarid) AS total_ejemplares,
    COUNT(p.prestamoid)  AS total_prestamos
  FROM syn_libro l
  JOIN syn_ejemplar ej
    ON ej.libroid = l.libroid
  LEFT JOIN syn_prestamo p
    ON p.libroid = l.libroid
   AND p.ejemplarid = ej.ejemplarid
   AND p.empleadoid IN (150, 180, 190)
   AND p.fecha_termino >= ADD_MONTHS(TRUNC(SYSDATE,'YYYY'), -24)
   AND p.fecha_termino <  ADD_MONTHS(TRUNC(SYSDATE,'YYYY'), -12)
  GROUP BY l.libroid, l.nombre_libro
) q;

COMMIT;

-- 5) Verificación (aquí sí ORDER BY)
SELECT COUNT(*) AS filas_control_stock
FROM control_stock_libros;

SELECT *
FROM control_stock_libros
ORDER BY libroid;