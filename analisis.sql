-- =====================================================================
-- Proyecto Capstone - analisis.sql
-- Limpieza y análisis de las ventas 2025 de la tienda.
-- Correr después de estructura.sql, conectado a capstone_project.
--
-- Pregunta de negocio: ¿quiénes y qué sostienen la facturación de la
-- tienda, y en qué meses se concentra? La idea es saber a qué clientes
-- cuidar, qué productos revisar en el catálogo y cuándo reforzar stock.
-- =====================================================================


-- ---------------------------------------------------------------------
-- 1. CHEQUEO DE CALIDAD
-- ---------------------------------------------------------------------

-- 1.1 Cuántos nulos hay en las columnas que después uso para calcular.
-- COUNT(columna) no cuenta los NULL, así que la resta da los faltantes.
SELECT
    COUNT(*)                          AS pedidos,
    COUNT(*) - COUNT(fecha_pedido)    AS sin_fecha,
    COUNT(*) - COUNT(precio_unitario) AS sin_precio,
    COUNT(*) - COUNT(descuento)       AS sin_descuento
FROM pedidos;

SELECT
    (SELECT COUNT(*) - COUNT(categoria) FROM productos) AS productos_sin_categoria,
    (SELECT COUNT(*) - COUNT(provincia) FROM clientes)  AS clientes_sin_provincia;

-- 1.2 Tipos de datos: fechas tienen que ser DATE/TIMESTAMP y montos NUMERIC
-- (no texto ni float, para que los totales no tengan errores de redondeo).
SELECT table_name, column_name, data_type
FROM information_schema.columns
WHERE table_schema = 'public'
  AND column_name IN ('fecha_pedido', 'fecha_carga', 'fecha_alta',
                      'precio_unitario', 'precio_lista', 'descuento', 'cantidad')
ORDER BY table_name, column_name;


-- ---------------------------------------------------------------------
-- 2. LIMPIEZA
-- Dejo los datos originales como están y armo una vista con los valores
-- corregidos. Todas las consultas del análisis leen de esta vista.
--
-- Decisiones sobre los nulos:
-- * fecha_pedido: si falta, uso la fecha de fecha_carga. El sistema
--   registra el pedido el mismo día de la compra o al siguiente, así que
--   en el peor caso corro la venta un día.
-- * precio_unitario: no uso directamente el precio de lista porque es el
--   de diciembre y durante el año hubo aumentos; eso inflaría las ventas
--   de los primeros meses. Primero tomo el precio promedio cobrado por ese
--   producto en el mismo mes y, si en ese mes no hay otro dato, recién ahí
--   el precio de lista.
-- * descuento: en NULL quiere decir que no se usó cupón, así que va 0.
-- * categoria y provincia: "Sin categoría" / "Sin dato", para que no
--   desaparezcan de los agrupamientos.
-- ---------------------------------------------------------------------

DROP VIEW IF EXISTS pedidos_limpios;

CREATE VIEW pedidos_limpios AS
WITH con_fecha AS (
    SELECT
        pe.*,
        COALESCE(pe.fecha_pedido, pe.fecha_carga::DATE) AS fecha
    FROM pedidos pe
),
con_precio_mes AS (
    SELECT
        cf.*,
        -- AVG ignora los NULL, así que es el promedio de los precios que sí se cargaron
        AVG(cf.precio_unitario) OVER (
            PARTITION BY cf.producto_id, DATE_TRUNC('month', cf.fecha)
        ) AS precio_promedio_mes
    FROM con_fecha cf
)
SELECT
    c.pedido_id,
    c.cliente_id,
    c.producto_id,
    COALESCE(pr.categoria, 'Sin categoría')                            AS categoria,
    c.fecha,
    c.cantidad,
    ROUND(COALESCE(c.precio_unitario, c.precio_promedio_mes, pr.precio_lista), 2) AS precio,
    COALESCE(c.descuento, 0)                                           AS descuento,
    ROUND(c.cantidad
          * COALESCE(c.precio_unitario, c.precio_promedio_mes, pr.precio_lista)
          * (1 - COALESCE(c.descuento, 0)), 2)                        AS importe,
    (c.precio_unitario IS NULL)                                        AS precio_imputado
FROM con_precio_mes c
JOIN productos pr ON pr.producto_id = c.producto_id;

-- 2.1 Control de la limpieza: la vista tiene que tener las mismas 330 filas
-- que pedidos (si el JOIN duplicara filas, esto lo mostraría) y ningún nulo.
SELECT
    (SELECT COUNT(*) FROM pedidos)          AS filas_original,
    COUNT(*)                                AS filas_vista,
    COUNT(*) - COUNT(fecha)                 AS fechas_nulas,
    COUNT(*) - COUNT(precio)                AS precios_nulos,
    SUM(CASE WHEN precio_imputado THEN 1 ELSE 0 END) AS precios_imputados
FROM pedidos_limpios;


-- ---------------------------------------------------------------------
-- 3. ANÁLISIS
-- ---------------------------------------------------------------------

-- 3.1 Top 5 clientes por gasto total.
-- Además del total, calculo qué parte de la facturación del año explica
-- cada uno, para ver si las ventas dependen de pocos clientes.
SELECT
    cl.nombre,
    COALESCE(cl.provincia, 'Sin dato')                       AS provincia,
    COUNT(*)                                                 AS pedidos,
    SUM(pl.importe)                                          AS gasto_total,
    ROUND(AVG(pl.importe), 2)                                AS ticket_promedio,
    ROUND(100 * SUM(pl.importe) / SUM(SUM(pl.importe)) OVER (), 1) AS pct_facturacion
FROM pedidos_limpios pl
JOIN clientes cl ON cl.cliente_id = pl.cliente_id
GROUP BY cl.cliente_id, cl.nombre, cl.provincia
ORDER BY gasto_total DESC
LIMIT 5;


-- 3.2 Ventas totales por mes.
-- Pongo unidades además de pesos: con precios que suben todos los meses,
-- un mes puede facturar más vendiendo lo mismo. La variación contra el mes
-- anterior sale con LAG.
WITH por_mes AS (
    SELECT
        DATE_TRUNC('month', fecha)::DATE AS mes,
        COUNT(*)                         AS pedidos,
        SUM(cantidad)                    AS unidades,
        SUM(importe)                     AS facturacion
    FROM pedidos_limpios
    GROUP BY DATE_TRUNC('month', fecha)
)
SELECT
    TO_CHAR(mes, 'YYYY-MM') AS mes,
    pedidos,
    unidades,
    facturacion,
    ROUND(100 * (facturacion / LAG(facturacion) OVER (ORDER BY mes) - 1), 1) AS var_pct_mes_anterior
FROM por_mes
ORDER BY mes;


-- 3.3 Los 3 productos menos vendidos (en unidades).
-- LEFT JOIN desde productos para que aparezcan también los que no se
-- vendieron nunca; con un JOIN común quedarían afuera y el ranking
-- mostraría productos que sí se venden.
SELECT
    pr.nombre,
    COALESCE(pr.categoria, 'Sin categoría') AS categoria,
    pr.precio_lista,
    COALESCE(SUM(pl.cantidad), 0)           AS unidades,
    COALESCE(SUM(pl.importe), 0)            AS facturacion
FROM productos pr
LEFT JOIN pedidos_limpios pl ON pl.producto_id = pr.producto_id
GROUP BY pr.producto_id, pr.nombre, pr.categoria, pr.precio_lista
ORDER BY unidades ASC, facturacion ASC
LIMIT 3;


-- 3.4 Ranking de pedidos por categoría con RANK().
-- Me quedo con los 3 pedidos más grandes de cada categoría para ver qué
-- tipo de compra mueve la aguja en cada una (un producto caro o varias
-- unidades de uno barato). Uso RANK y no ROW_NUMBER para no dejar afuera
-- pedidos empatados.
WITH ranking AS (
    SELECT
        pl.categoria,
        pl.pedido_id,
        pl.fecha,
        cl.nombre  AS cliente,
        pr.nombre  AS producto,
        pl.cantidad,
        pl.importe,
        RANK() OVER (PARTITION BY pl.categoria ORDER BY pl.importe DESC) AS puesto
    FROM pedidos_limpios pl
    JOIN clientes  cl ON cl.cliente_id  = pl.cliente_id
    JOIN productos pr ON pr.producto_id = pl.producto_id
)
SELECT categoria, puesto, pedido_id, fecha, cliente, producto, cantidad, importe
FROM ranking
WHERE puesto <= 3
ORDER BY categoria, puesto;


-- 3.5 Perfil del cliente más leal: segmentos según cantidad de pedidos.
-- Los cortes (10 o más, 4 a 9, 1 a 3) los elegí mirando la distribución:
-- hay un grupo chico que compra muy seguido y una mayoría que
-- compra un par de veces. LEFT JOIN para contar también a quien no compró.
WITH por_cliente AS (
    SELECT
        cl.cliente_id,
        COUNT(pl.pedido_id)          AS pedidos,
        COALESCE(SUM(pl.importe), 0) AS gasto
    FROM clientes cl
    LEFT JOIN pedidos_limpios pl ON pl.cliente_id = cl.cliente_id
    GROUP BY cl.cliente_id
),
segmentado AS (
    SELECT
        *,
        CASE
            WHEN pedidos >= 10 THEN '1. Frecuente (10+ pedidos)'
            WHEN pedidos >= 4  THEN '2. Regular (4 a 9)'
            WHEN pedidos >= 1  THEN '3. Ocasional (1 a 3)'
            ELSE                    '4. Sin compras'
        END AS segmento
    FROM por_cliente
)
SELECT
    segmento,
    COUNT(*)                                                  AS clientes,
    SUM(pedidos)                                              AS pedidos,
    SUM(gasto)                                                AS facturacion,
    ROUND(100 * SUM(gasto) / SUM(SUM(gasto)) OVER (), 1)      AS pct_facturacion,
    ROUND(SUM(gasto) / NULLIF(SUM(pedidos), 0), 2)            AS ticket_promedio
FROM segmentado
GROUP BY segmento
ORDER BY segmento;
