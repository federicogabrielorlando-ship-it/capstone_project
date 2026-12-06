# Proyecto Capstone: ventas 2025 de una tienda online de artículos deportivos

Proyecto final del curso de SQL de Coderhouse. Es un análisis exploratorio en PostgreSQL sobre las ventas de un año de una tienda online, desde la carga y limpieza de los datos hasta las conclusiones.

## El problema de negocio

La tienda quiere saber quiénes y qué sostienen su facturación, y en qué meses se concentra. Con eso puede decidir a qué clientes cuidar, qué productos revisar en el catálogo y cuándo reforzar stock y promociones.

Las preguntas que respondo:

1. ¿Quiénes son los 5 clientes que más gastaron y cuánto pesan en el total?
2. ¿Cómo se reparten las ventas a lo largo del año?
3. ¿Cuáles son los 3 productos que menos se venden?
4. ¿Cuáles son los pedidos más grandes de cada categoría?
5. ¿Cómo es el cliente más leal y cuánto aporta cada tipo de cliente?

## Los datos

Usé la opción de la consigna de armar yo mismo las tres tablas. Los datos son inventados y cubren de enero a diciembre de 2025:

- `productos` (22 filas): nombre, categoría y precio de lista vigente a diciembre.
- `clientes` (40 filas): nombre, email, provincia y fecha de alta.
- `pedidos` (330 filas): cliente, producto, fecha de compra, fecha en que el sistema lo registró, cantidad, precio cobrado y descuento. Cada pedido es de un solo producto.

`pedidos` se une con `clientes` y con `productos` por claves foráneas (`cliente_id` y `producto_id`).

Para que la limpieza tuviera sentido dejé datos sin cargar a propósito, como pasaría con una carga real que falla:

| Columna | Nulos |
|---|---|
| `pedidos.fecha_pedido` | 9 |
| `pedidos.precio_unitario` | 17 |
| `pedidos.descuento` | 137 |
| `productos.categoria` | 1 |
| `clientes.provincia` | 3 |

## Limpieza

Los datos originales quedan como están. En `analisis.sql` armo una vista, `pedidos_limpios`, con los valores corregidos, y todo el análisis lee de ahí. Lo que hice con cada nulo:

- **Fecha de compra**: la reemplazo con `COALESCE` por la fecha de `fecha_carga`. El sistema registra cada pedido el mismo día de la compra o al siguiente, así que como mucho corro una venta un día.
- **Precio cobrado**: no usé directo el precio de lista porque es el de diciembre y durante el año los precios subieron todos los meses; eso inflaba las ventas de los primeros meses. Primero tomo el precio promedio que se cobró por ese producto en el mismo mes (con `AVG() OVER`) y solo si no hay otro dato ese mes uso el de lista. De los 17 precios faltantes, 12 salieron del promedio del mes y 5 del precio de lista.
- **Descuento**: si está en NULL es que no se usó cupón, así que va 0.
- **Categoría y provincia**: "Sin categoría" y "Sin dato", para que no se pierdan al agrupar.

También revisé los tipos con `information_schema.columns`: fechas en `DATE`/`TIMESTAMP` y montos en `NUMERIC`. Al final de la limpieza hay un control: la vista tiene las mismas 330 filas que la tabla original (o sea que el JOIN con `productos` no duplicó nada) y ya no quedan fechas ni precios nulos.

## Hallazgos

La facturación total de 2025 fue de **$15.749.485**.

**1. Pocos clientes explican más de la mitad de las ventas.** Los 5 que más gastaron suman el 55% de la facturación del año. El primero, de Santa Fe, explica por sí solo el 14,1%. Tres de los cinco hicieron 40 pedidos o más en el año.

| Cliente | Provincia | Pedidos | Gasto total | % del total |
|---|---|---|---|---|
| Santiago Romero | Santa Fe | 40 | $2.225.765 | 14,1% |
| Lautaro Benítez | Mendoza | 40 | $1.872.295 | 11,9% |
| Sofía Rodríguez | Córdoba | 46 | $1.869.525 | 11,9% |
| Rocío Giménez | Córdoba | 20 | $1.448.950 | 9,2% |
| Nicolás Ruiz | Buenos Aires | 26 | $1.239.220 | 7,9% |

**2. El año cierra mucho más fuerte de lo que arranca.** Diciembre fue el mejor mes ($2.039.400 y 65 unidades) y febrero el peor ($372.890 y 18 unidades). El segundo semestre facturó $9.105.660 contra $6.643.825 del primero (+37%), pero las unidades crecieron casi lo mismo (273 contra 206, +33%), así que la suba no es solo por los aumentos de precio: se vendió más. Noviembre tuvo la misma cantidad de pedidos que diciembre (41) pero facturó bastante menos, porque fue el mes con más descuentos: 29 de esos 41 pedidos usaron cupón. Los saltos grandes de un mes a otro, como el +366% de marzo, hay que leerlos con cuidado porque vienen de meses con muy pocas ventas (febrero tuvo 13 pedidos).

**3. Los menos vendidos son sobre todo los productos más caros.** El rodillo de entrenamiento ($420.000) no se vendió nunca y el banco de pesas ($185.000) se vendió 2 veces. El tercero es la gorra de silicona, con 6 unidades y $33.100 en todo el año. Sin el `LEFT JOIN` el rodillo no aparecería en la lista, porque no tiene ningún pedido.

**4. Cada categoría se mueve distinto.** En Running y Fitness los pedidos más grandes son de un solo producto caro (reloj GPS, banco de pesas). En Natación y en la botella térmica, en cambio, son compras de varias unidades de productos baratos. Hay empates en el ranking (por ejemplo dos cascos de ciclismo en el puesto 1) porque se vendieron al mismo precio en el mismo mes; con `RANK()` los dos quedan en el mismo puesto y el siguiente pasa al 3. La botella térmica no tiene categoría cargada y aparece como "Sin categoría".

**5. El cliente leal compra seguido y aporta casi el 70%.** Separé a los clientes según cuántos pedidos hicieron:

| Segmento | Clientes | Pedidos | % de la facturación | Ticket promedio |
|---|---|---|---|---|
| Frecuente (10 o más) | 9 | 219 | 69,4% | $49.927 |
| Regular (4 a 9) | 16 | 92 | 27,3% | $46.650 |
| Ocasional (1 a 3) | 11 | 19 | 3,3% | $27.566 |
| Sin compras | 4 | 0 | 0% | - |

9 de los 40 clientes generan el 69,4% de lo que se factura. Además gastan más por pedido que los ocasionales, no solo compran más veces. Hay 4 clientes registrados que nunca compraron.

### Qué haría con esto

- Cuidar a los clientes frecuentes (beneficios, envío gratis, aviso de novedades), porque perder a uno solo del top 5 se siente en el total.
- Planificar stock y campañas para el último trimestre, que concentra $5.375.175 (34% del año).
- Revisar los descuentos de noviembre: trajeron pedidos pero bajaron la facturación por pedido.
- Para el rodillo y el banco de pesas, probar cuotas o dejar de tenerlos en stock. La gorra de silicona se podría ofrecer junto con las antiparras.
- Cargar la categoría de la botella térmica y corregir la carga para que no falten fechas ni precios.

## Cómo ejecutarlo

Lo probé en PostgreSQL 16.

**Desde la terminal (psql):**

```
psql -U postgres -f estructura.sql
psql -U postgres -d capstone_project -f analisis.sql
```

`estructura.sql` crea la base y se conecta solo. Si la base ya existe, la primera línea da un error que se puede ignorar: el resto borra las tablas y las vuelve a crear.

**Desde pgAdmin o DBeaver:**

1. Ejecutar solo la línea `CREATE DATABASE capstone_project;`.
2. Abrir una consulta conectada a `capstone_project` y ejecutar el resto de `estructura.sql` (la línea `\c` es solo para psql, se puede borrar).
3. Ejecutar `analisis.sql`. Conviene correr las consultas de a una para ver cada resultado; pgAdmin muestra solo el de la última si se ejecuta todo junto.

## Archivos

- `estructura.sql`: creación de la base y las tablas, índices y carga de datos.
- `analisis.sql`: chequeo de calidad, limpieza (vista `pedidos_limpios`) y las 5 consultas de análisis comentadas.
- `README.md`: este archivo.
