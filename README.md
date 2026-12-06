# Proyecto Capstone: ventas 2025 de una tienda online de artículos deportivos

Proyecto final del curso de SQL de Coderhouse. Es un análisis exploratorio en PostgreSQL sobre las ventas de un año de una tienda online, desde la carga y limpieza de los datos hasta las conclusiones.

## El problema de negocio

La tienda quiere entender de dónde viene lo que factura. Con los datos de 2025 me propuse ver qué clientes compran más, qué productos casi no se venden y cómo cambian las ventas mes a mes, para tener números concretos a la hora de decidir promociones y stock.

Las preguntas que respondo son:

1. ¿Quiénes son los 5 clientes que más gastaron y qué porcentaje del total representan?
2. ¿Cuánto se vendió cada mes?
3. ¿Cuáles son los 3 productos que menos se vendieron?
4. ¿Cuáles fueron los pedidos más grandes de cada categoría?
5. ¿Cuánto aportan los clientes que compran seguido comparados con los que compran poco?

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

- Fecha de compra: la reemplazo con `COALESCE` por la fecha de `fecha_carga`. El sistema registra cada pedido el mismo día de la compra o al siguiente, así que como mucho corro una venta un día.
- Precio cobrado: no usé directo el precio de lista porque es el de diciembre y durante el año los precios subieron todos los meses, y eso inflaba las ventas de los primeros meses. Primero tomo el precio promedio que se cobró por ese producto en el mismo mes (con `AVG() OVER`) y solo si no hay otro dato ese mes uso el de lista. De los 17 precios faltantes, 12 salieron del promedio del mes y 5 del precio de lista.
- Descuento: si está en NULL es que no se usó cupón, así que va 0.
- Categoría y provincia: "Sin categoría" y "Sin dato", para que no se pierdan al agrupar.

También revisé los tipos con `information_schema.columns`: fechas en `DATE`/`TIMESTAMP` y montos en `NUMERIC`. Al final de la limpieza hay un control: la vista tiene las mismas 330 filas que la tabla original (o sea que el JOIN con `productos` no duplicó nada) y ya no quedan fechas ni precios nulos.

## Hallazgos

En total la tienda facturó $15.749.485 en 2025.

### 1. Top 5 clientes

| Cliente | Provincia | Pedidos | Gasto total | % del total |
|---|---|---|---|---|
| Santiago Romero | Santa Fe | 40 | $2.225.765 | 14,1% |
| Lautaro Benítez | Mendoza | 40 | $1.872.295 | 11,9% |
| Sofía Rodríguez | Córdoba | 46 | $1.869.525 | 11,9% |
| Rocío Giménez | Córdoba | 20 | $1.448.950 | 9,2% |
| Nicolás Ruiz | Buenos Aires | 26 | $1.239.220 | 7,9% |

Entre los cinco suman el 55% de lo facturado en el año. Santiago Romero, el primero, representa él solo el 14,1%, que es mucho para un cliente: si deja de comprar se nota en el total. Tres de los cinco hicieron 40 pedidos o más.

### 2. Ventas por mes

Diciembre fue el mejor mes ($2.039.400 y 65 unidades) y febrero el peor ($372.890 y 18 unidades). El segundo semestre facturó $9.105.660 y el primero $6.643.825, un 37% más. Como los precios subieron durante el año miré también las unidades, que pasaron de 206 a 273 (+33%). O sea que además de los aumentos se vendió más cantidad.

Noviembre me llamó la atención. Tuvo 41 pedidos, igual que diciembre, pero facturó bastante menos ($1.722.670). Fue el mes con más descuentos: 29 de los 41 pedidos usaron cupón.

La variación de marzo da +366%, pero ese número está inflado porque se compara contra febrero, que tuvo solo 13 pedidos.

### 3. Productos menos vendidos

El rodillo de entrenamiento ($420.000) no se vendió ninguna vez en el año y el banco de pesas ($185.000) se vendió 2 veces. Los dos están entre los productos más caros del catálogo. El tercero es la gorra de silicona, con 6 unidades y $33.100 en todo el año.

El rodillo aparece en la lista por el `LEFT JOIN`. Con un `JOIN` común no saldría, porque no tiene ningún pedido.

### 4. Pedidos más grandes por categoría

En Running los tres pedidos más grandes son relojes GPS y en Fitness los dos primeros son bancos de pesas. En Natación y con la botella térmica pasa lo contrario: los pedidos más grandes son de 2 o 3 unidades de productos más baratos.

En Ciclismo y en Fútbol hay empates (dos pedidos en el puesto 1 y dos en el 3) porque es el mismo producto vendido al mismo precio. `RANK()` les da el mismo puesto y saltea el número siguiente.

La botella térmica figura como "Sin categoría" porque no tiene la categoría cargada.

### 5. Clientes según cuántas veces compraron

| Segmento | Clientes | Pedidos | % de la facturación | Ticket promedio |
|---|---|---|---|---|
| Frecuente (10 o más) | 9 | 219 | 69,4% | $49.927 |
| Regular (4 a 9) | 16 | 92 | 27,3% | $46.650 |
| Ocasional (1 a 3) | 11 | 19 | 3,3% | $27.566 |
| Sin compras | 4 | 0 | 0% | - |

Los 9 clientes que hicieron 10 pedidos o más generan el 69,4% de la facturación. Su ticket promedio ($49.927) también es más alto que el de los ocasionales ($27.566). Hay 4 clientes registrados que nunca compraron.

### Qué haría con esto

- Armar algún beneficio para los clientes frecuentes, porque de ellos depende casi el 70% de lo que se vende.
- Reforzar el stock para octubre, noviembre y diciembre. Esos tres meses suman $5.375.175, el 34% del año.
- Revisar los descuentos de noviembre. Hubo más pedidos que en octubre, pero cada uno dejó menos plata.
- Probar si el rodillo y el banco de pesas se venden mejor en cuotas y, si no, sacarlos del catálogo.
- Ofrecer la gorra de silicona junto con las antiparras.
- Cargarle la categoría a la botella térmica y revisar por qué en la carga se pierden fechas y precios.

## Cómo ejecutarlo

Lo probé en PostgreSQL 16.

**Desde la terminal (psql):**

```
psql -U postgres -f estructura.sql
psql -U postgres -d capstone_project -f analisis.sql
```

`estructura.sql` crea la base y se conecta solo. Si la base ya existe, el `CREATE DATABASE` da un error que se puede ignorar, porque el resto del script borra las tablas y las vuelve a crear.

**Desde pgAdmin o DBeaver:**

1. Ejecutar solo la línea `CREATE DATABASE capstone_project;`.
2. Abrir una consulta conectada a `capstone_project` y ejecutar el resto de `estructura.sql`, desde los `DROP` hasta el final (la línea `\c` es solo para psql, se puede borrar).
3. Ejecutar `analisis.sql`. Conviene correr las consultas de a una para ver cada resultado. Si se ejecuta todo junto, pgAdmin muestra solo el de la última.

## Archivos

- `estructura.sql`: creación de la base y las tablas, índices y carga de datos.
- `analisis.sql`: chequeo de calidad, limpieza (vista `pedidos_limpios`) y las 5 consultas de análisis comentadas.
- `README.md`: este archivo.
