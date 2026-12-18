# Restful Booker: API Testing con Postman y Newman

[![API tests (Newman)](https://github.com/Frannmoreno/restful-booker-postman-tests/actions/workflows/newman.yml/badge.svg)](https://github.com/Frannmoreno/restful-booker-postman-tests/actions/workflows/newman.yml)

Colección de pruebas de API sobre [Restful Booker](https://restful-booker.herokuapp.com), una API pública de reservas de hotel creada para practicar testing. Documentación de la API: https://restful-booker.herokuapp.com/apidoc/index.html

## Propósito

Vengo de QA manual, funcional y exploratorio en productos SaaS. Este proyecto es el segundo paso de mi camino hacia la automatización (el primero fue una [suite E2E con Playwright](https://github.com/TU-USUARIO/saucedemo-playwright)) y apunta a algo concreto: **no solo ejecutar requests, sino verificar que la API se comporta correctamente en cada paso**, incluyendo lo que no debería pasar.

## Cómo lo construí

Lo armé paso a paso, a mano, y usé a Claude (IA de Anthropic) como apoyo para aprender: me explicó conceptos, revisó mis dudas y discutimos qué validar en cada caso. Las pruebas, los errores y los hallazgos los resolví y los confirmé yo mismo ejecutando las requests. Un ejemplo: en un momento Postman sugirió "arreglar" un test cambiando el valor esperado para que coincidiera con la respuesta. Lo rechacé, porque eso tapaba un comportamiento de la API que justamente valía la pena documentar (ver Hallazgos).

## Qué cubre

La colección tiene **17 requests y 32 aserciones**.

| Área | Qué se valida |
|---|---|
| Salud | `GET /ping` |
| Lectura | Listado de reservas (estructura, tiempo de respuesta) y detalle de una reserva (campos principales) |
| Autenticación | Creación de token con credenciales válidas; caso negativo con credenciales inválidas |
| Creación | `POST /booking`: la respuesta coincide con lo enviado y el `GET` posterior confirma que quedó guardado |
| Actualización | `PUT` y `PATCH`: cambios reflejados, campos no enviados preservados, estado final verificado con `GET` |
| Seguridad | `PUT` y `DELETE` sin token rechazados, y verificación de que la reserva **no se modificó ni se borró** |
| Borrado | `DELETE` con token y verificación de que la reserva ya no existe (404) |

## Stack

- Postman (diseño de la colección) y Newman (ejecución por línea de comandos)
- Reporte HTML con `newman-reporter-htmlextra`
- GitHub Actions para CI
- Docker

## Decisiones de diseño

- **Sin IDs fijos.** La API se resetea cada 10 minutos, así que los tests obtienen o crean sus propios datos y los encadenan con variables (`bookingId`, `newBookingId`, `token`).
- **Verificar el estado real, no solo la respuesta.** Después de cada `POST`, `PUT`, `PATCH` y `DELETE` hay un `GET` que confirma lo que quedó persistido. La respuesta de un pedido dice lo que la API *afirma* que hizo, y el `GET` confirma lo que *hizo*.
- **Estado esperado en una variable.** Una variable (`expectedBooking`) acumula cómo debería quedar la reserva (lo enviado en el `PUT` más lo del `PATCH`), y los `GET` de verificación comparan contra eso sin valores escritos a mano.
- **Datos centinela en los casos negativos.** El `PUT` sin token usa valores claramente distintos a los de la reserva ("Intruso", 9999), de modo que si la API lo aceptara por error, el `GET` posterior lo delataría.
- **Un caso negativo cambia una sola cosa.** El pedido sin token es igual al que funciona, salvo por el token, para saber a qué se debe el rechazo.
- **Environment para lo que cambia por ambiente** (`baseUrl`) y variables de colección para lo que se calcula en ejecución.
- **El camino feliz se confirma antes que el caso negativo.** Si el pedido válido ya devolviera 403, un negativo con 403 no demostraría nada.

## Hallazgos

Comportamientos que observé al ejecutar la API y que no coinciden con lo que esperaría de una API bien diseñada. Los tests que los cubren llevan `[KNOWN ISSUE]` en el nombre: pasan hoy y avisan si el comportamiento cambia.

| # | Endpoint | Observado | Esperado | Impacto |
|---|---|---|---|---|
| 1 | `POST /auth` con credenciales inválidas | 200 OK, sin token en el body | 401 Unauthorized | Un cliente que solo mire el status cree que se autenticó |
| 2 | `POST /booking` con fecha `2026-12-018` | 200 OK, guardada como `2026-12-18` | 400 Bad Request | La API corrige datos inválidos en silencio y oculta errores del cliente |
| 3 | `DELETE /booking/:id` exitoso | 201 Created | 200 OK o 204 No Content | 201 significa "creado", no "borrado" |
| 4 | `PUT`/`DELETE` sin token | 403 Forbidden | 401 Unauthorized (no hay identidad) o 403, según el criterio | Menor: es discutible, lo dejo anotado |
| 5 | `GET /ping` | 201 Created | 200 OK | Menor |

## Estructura

```
├── collections/      Colección de Postman exportada
├── environments/     Environment exportado (baseUrl y credenciales públicas de la API)
├── Dockerfile        Imagen para ejecutar la colección en un contenedor
├── .dockerignore     Archivos que no entran a la imagen
├── package.json
├── package-lock.json
└── .github/
    └── workflows/    Pipeline de CI (newman.yml)
```

## Cómo correrlo

**En Postman**
1. Importá el archivo de `collections/` y el de `environments/`.
2. Seleccioná el environment `Restful Booker - Prod`.
3. Abrí el Collection Runner y ejecutá la colección **en orden**: algunas requests dependen de variables que crean las anteriores.

**Con Newman (línea de comandos)**
```bash
npm install
npm test                # resultado en la terminal
npm run test:report     # además genera reports/report.html
```
Si alguna aserción falla, Newman termina con código de salida distinto de 0, que es lo que lee el pipeline de CI.

## Docker

La colección también corre dentro de un contenedor, para que el entorno sea el mismo en cualquier máquina.

```bash
docker build -t restful-booker-tests .
docker run --rm -v "$(pwd)/reports:/app/reports" restful-booker-tests
```

- El `Dockerfile` parte de `node:lts-slim`, instala las dependencias con `npm ci` y ejecuta `npm run test:report`.
- Copia primero `package.json` y `package-lock.json` y después la colección, para que Docker reutilice la capa de dependencias mientras no cambien.
- `-v` conecta la carpeta `reports/` de tu máquina con la del contenedor; sin eso, el reporte quedaría adentro y se perdería al borrarse el contenedor.
- El contenedor devuelve el código de salida de Newman.

## Jenkins

Además de GitHub Actions, el repo incluye un `Jenkinsfile` con un pipeline declarativo que:

1. Instala dependencias con `npm ci`.
2. Ejecuta la colección con Newman (`npm run test:report`).
3. Archiva el reporte HTML aunque el build falle (`post { always { ... } }`).

Lo ejecuto en una instancia local de Jenkins corriendo en Docker, con una imagen propia que agrega la librería `libatomic1`, que necesita el Node descargado por el plugin NodeJS. El puerto se publica solo en `127.0.0.1` y no se expone a la red.

## Integración continua

El workflow de GitHub Actions se ejecuta en cada push a `main`, en cada pull request y de forma manual, y tiene dos jobs:

1. **`newman`:** instala dependencias con `npm ci`, ejecuta la colección con el reporte HTML y lo publica como artifact (`newman-report`).
2. **`docker`:** corre **después** del primero (`needs: newman`), construye la imagen, ejecuta la colección dentro del contenedor y publica su reporte (`newman-report-docker`).

El reporte se sube siempre (`if: always()`), incluso cuando hay tests fallidos, que es cuando más se necesita. Validé el pipeline provocando un fallo a propósito (un `201` cambiado por `200`): el job quedó en rojo y el reporte igual se subió.

El segundo job espera al primero para que no se ejecuten a la vez contra la misma API pública, que es compartida y se resetea cada 10 minutos.

## Alcance y límites

- Restful Booker es una API de práctica: los datos y las credenciales (`admin` / `password123`) son públicos.
- Es un proyecto de aprendizaje. No cubre carga, seguridad en profundidad ni contratos formales (schemas).
- No probé un `DELETE` sobre un ID inexistente.
- El CI depende de una API pública ajena: si está caída o lenta, el pipeline puede fallar sin que haya un bug en los tests. En un producto real correría contra un ambiente propio y controlado.
- La API se comparte con otras personas, así que una ejecución puede verse afectada por tráfico ajeno.

## Próximos pasos

- [x] Reporte HTML con `newman-reporter-htmlextra`
- [x] Ejecución automática en cada push con GitHub Actions
- [x] Ejecución en contenedor con Docker
- [ ] Replicar los casos con Playwright API testing
- [ ] Validación de schemas de respuesta
- [ ] Caso de `DELETE` sobre un ID inexistente
- [ ] Pipeline equivalente en Jenkins

## Sobre mí

Franco Moreno, QA de productos SaaS. Experiencia en QA funcional, exploratorio y de regresión, diseño de casos, seguimiento de defectos y validación de releases. Sumando automatización y buscando oportunidades como QA Analyst, Manual QA, QA Engineer o evaluación de calidad de IA.