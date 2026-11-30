# Auditoría — Extra 300 EP en Blender (v14: capota fluida con tomas y salida de aire; v13: hélice APC 9x6E, spinner y motor 2830; v12b: skin de film transparente; v12: física del film termorretráctil; v11: servos, mandos y bisagras; v10.1: lomo, cubierta y parabrisas lisos; v10: canopy integrado al fuselaje; v9: brazos y manos naturales; v8: piloto y cabina realistas; v7: fluidez del canopy; v6: cabina y capota; v5: ala; v4: fuselaje)

**Planos analizados**
- `Extra_300EP_Plan.pdf` es el plano principal (Roger Hardie, A0, escala 1:1).
- `extra_300.pdf` es el mismo plano, salvo un detalle: no dibuja el tubo del ala en la vista superior.
- `pdfjoiner.pdf` son piezas de corte láser de un Extra más grande. Lo usé solo como referencia de detalle.

## 000000000000. v14: capota (cowling): forma, tomas de aire y fluidez

**Referencias**
- **Manda el plano:** contorno 4 (vista lateral) y contorno 989 (vista superior).
  - Vista lateral: techo de 32.36 a 18.62 y mentón de −68.93 a −26.56.
  - Vista superior: costados rectos de 62.04 a 60.77 y esquina circular de R 18.13 hasta un frente plano en X 866.71, de ±42.6 mm.
- **El plano no dibuja tomas ni salida.** Siguen la disposición de los cowlings reales: dos tomas de aire frío a los lados del spinner y una salida de aire caliente mayor por abajo, de al menos 1.4 veces el área de entrada.

**Qué estaba mal en v13**
- Frente plano tipo placa, con una arista visible alrededor: el filete de 2.4 mm caía sobre un frente que no era tangente.
- Esquina de la vista superior hecha con tramos rectos y mezclas C1: reflejos ondulados.
- Tomas elípticas cortadas a cuchillo, sin labio, y salida rectangular.

**Forma nueva** (`ex_capota.py`)
- **Siluetas del plano:**
  - Techo y mentón: splines de suavizado C2.
  - Esquina de la vista superior: circular exacta (R 18.13), tangente a la cara delantera.
- **Sección:**
  - Va de la caja de F1 (lomo elíptico q 2.15 y chaflán inferior de 24.9 × 36.4) a un rectángulo redondeado en el frente, con transición C2.
  - Esquinas superelípticas de q 2.4, con curvatura continua contra el costado plano.
  - Tamaños de esquina monótonos, para que no se abulte a media capota.
- **Filete del frente:** variable, de 2.6 mm arriba, 2.0 mm abajo y 0 a los lados, donde la esquina del plano ya es tangente.
- **Cara delantera:** plana, mallada en anillos concéntricos para que el sombreado quede limpio.
- **Mallado:** anillos remuestreados por longitud de arco ponderada con la curvatura (288 puntos), con más puntos en el larguero superior de la caja y en las esquinas.
- **Borde trasero:** el film del fuselaje llega hasta X 798 bajo la capota.
  - La carcasa de 0.9 mm va 0.6–1.0 mm por encima del film, y esa diferencia se desvanece hasta X 830 (C2).
  - No hay cruce: queda a 0.08 mm.
- **Tomas:** redondas de Ø12 en s ±31.6, Z −3.25.
  - Labio enrollado de 1.6 mm, pintado, que nace tangente a la cara.
  - Ducto oscuro de 7 mm hacia la bancada.
- **Aro del spinner:** borde enrollado de 1.2 mm con collar de 2.6 mm.
- **Salida:** ranura redondeada de 16 × 34 mm (R 5) en el fondo, en X 800.5–816.5, delante de donde termina el film.
  - Se ve el ESC adentro.
  - Área de 522 mm², 2.3 veces la de las tomas (226 mm²).
- **Cantos:** redondeados a 0.3 mm en el borde trasero y en la ranura.
- **Tornillos:** M2.5 de cabeza alomada con hexágono, apoyados en la piel.

**Auditoría** (`ex_capota_audit.py` → `auditoria_capota.json`)

| Control | Resultado |
|---|---|
| Silueta lateral contra el plano | ≤ 0.53 mm (de X 822 al frente); 0.6–1.05 mm en X 796–811 por la holgura sobre el film |
| Silueta superior contra el plano | ≤ 0.49 mm en la esquina; 0.71 mm en X 789.8 |
| Cara delantera | X 866.73 (plano 866.71); ancho 86.6 mm (plano 85.3) |
| Holgura con la placa de motor / bancada / F1 | 1.13 / 1.4 / 2.6 mm |
| Holgura con lo que gira, en una vuelta | hélice 2.84, base del spinner 2.66, cono 3.65, campana 10.17 mm |
| Ángulo entre caras vecinas de la piel exterior | p50 0.33°, p99 4.65°, máximo 5.63° (en v13 llegaba a 16° en el larguero) |
| Aristas no manifold | 0 en la capota, los labios y los tornillos |
| Interferencias de cabina y capota | 0 mm³ |

- **Peso y CG:** 812 g y 35.4 % de la CMA.
- **Imágenes:**
  - `Extra300_capota_v13_vs_v14.jpg`: frente, tres cuartos y bandas de reflejo, antes y ahora.
  - `Extra300_capota_v14.jpg` y `renders_capota/`: Cycles de 32 muestras.

## 00000000000. v13: hélice APC 9x6E, spinner con base y adaptador, motor outrunner 2830

**Fuentes**
- **Plano:** hélice eléctrica 9" × 6, spinner Ø38.6 desde X 869.3 con la punta en 904.5, outrunner brushless para LiPo 11.1 V y 112 W/lb (unos 190 W para este avión).
  - El motor recomendado del plano ("KM 0283010") no aparece en ninguna búsqueda. Usé un outrunner de la clase 2830, que es lo que piden una 9×6 en 3S y esa potencia.
- **Pala:** UIUC Propeller Data Site, `apce_9x6_geom` (cuerda y ángulo medidos cada 0.05 R en una APC 9x6E real).
- **APC 9x6E:** cubo de 20.32 × 9.9 mm, agujero de 6.35 mm con anillos adaptadores y 17.86 g.
- **Motor 2830:** 28 × 30 mm, estator 2212, 12 ranuras y 14 polos, eje de 3.17 mm, tornillos M3 a 16 y 19 mm, unos 58 g.

**Hélice** (`Helice_9x6E`, una sola pieza: cubo y palas unidos por booleano, sin caras internas)
- **Perfil:** comba tipo E63 del 5 % en la parte interior que pasa a tipo Clark Y del 3.5 % en la punta, como hace APC.
- **Espesor:** 20 % en la raíz y 7.3–8 % en el resto, con borde de salida de 0.3 mm.
- **Raíz:** la sección se vuelve gruesa y estrecha hasta caber en los 9.9 mm del cubo.
- **Punta:** redondeada en semielipse entre 0.965 R y R.
- **Giro y orientación:** sentido normal (antihorario visto de frente), con la cara plana hacia el avión.

| r/R | Cuerda medida (mm) | UIUC | β medido | UIUC |
|---|---|---|---|---|
| 0.25 | 20.81 | 20.92 | 38.56° | 38.78° |
| 0.40 | 25.33 | 25.49 | 28.41° | 28.5° |
| 0.50 | 24.69 | 24.8 | 23.45° | 23.58° |
| 0.60 | 22.41 | 22.52 | 19.87° | 19.99° |
| 0.75 | 17.03 | 17.14 | 16.32° | 16.37° |
| 0.90 | 11.07 | 11.2 | 13.19° | 13.4° |

- **Medidas:** diámetro 228.6 mm y cubo de 9.9 mm. Paso geométrico a 0.75 R: 6.21" (la APC real mide lo mismo).
- **Masa:** volumen 8.83 cm³, que da 15.1–17.6 g con la densidad del compuesto APC (60 % de fibra). Coincide con los 17.86 g de catálogo, que son los que entran en el balance.

**Spinner de 38.6 mm**
- **Cono:** nylon de 1.1 mm pintado de rojo, macizo en la punta.
- **Base de aluminio:**
  - Brida de Ø38.6 × 1.2 mm.
  - Hombro donde encaja el cono, con 0.06–0.12 mm de holgura.
  - Buje central de Ø12 que llega al cubo de la hélice.
  - Dos torretas roscadas M2 a 90° de las palas, sujetas con dos tornillos M2 × 5 de cabeza alomada Phillips.
- **Ranuras:** siguen la sección de la raíz de la pala más 0.8 mm, como se recorta un spinner a mano. Holgura medida pala–ranura: 0.708 mm.

**Adaptador de pinza (collet) y apriete**
- **Pinza:** de latón, partida en 3, agarra 5.6 mm del eje de 3.17 mm.
- **Cuerpo:** aluminio de Ø9 moleteado, con espárrago M5 × 0.8 de rosca helicoidal real (derecha).
- **Pila de apriete:** base del spinner, anillo de 5 mm dentro del cubo de la hélice, hélice, arandela M5 y tuerca autoblocante (se ve el anillo de nylon). Asoman 1.5 mm de rosca.
- **Masas por volumen:** spinner completo 9.8 g; adaptador, arandela y tuerca 3.4 g.

**Motor outrunner 2830 detrás de la placa** (montaje frontal con el eje invertido)
- **Por qué va detrás:** en el plano, la capota se cierra en X 866.9 y el spinner empieza 2 mm más adelante, así que no cabe un motor delante de la placa. Va dentro de la bancada, con el eje saliendo por el agujero de 14 mm.
- **Base fija de aluminio:** buje de rodamiento dentro de la placa, 3 ventilaciones y salida de cables abajo.
- **Campana:** negra con aro rojo anodizado, 6 ventanas en el fondo y buje trasero con 2 prisioneros M3.
- **Interior:** 14 imanes y estator de 12 dientes con bobinado de cobre, que se ve por las ventanas y por la boca. Clip E en el eje.
- **Fijación:** 4 tornillos allen M3 × 6 de cabeza baja desde la cara delantera de la placa, con el patrón de 16/19 mm.
  - La placa de motor se reperforó: tenía 4 agujeros a ±8.5 mm que no corresponden a ningún motor.
- **Cables:** funda termorretráctil, 3 fases de silicona 18 AWG y balas de oro de 3.5 mm con termo azul, amarillo y rojo hasta el ESC.

**Qué gira:** 18 piezas cuelgan de `Pivote_Helice` (hélice, spinner, adaptador, tuerca, eje, campana, imanes, prisioneros y clip). Girar el pivote en +X local es el sentido real de giro.

**Auditoría** (`ex_helice_audit.py` → `auditoria_helice.json`): distancias mínimas entre lo que gira y lo fijo, en una vuelta completa cada 15°.

| Par | Mínimo (mm) |
|---|---|
| Hélice – capota | 2.671 |
| Base del spinner – capota | 2.059 |
| Cono – capota | 3.129 |
| Adaptador – cabezas de los tornillos del motor | 0.75 |
| Eje – buje de la base | 0.112 |
| Clip E – base y placa | 0.15 |
| Campana – base fija | 1.3 |
| Imanes – estator (entrehierro) | 0.39 |
| Campana – funda y cables | 0.8 |
| Campana – bancada | 6.1 |
| Campana – ESC | 11.35 |

- **Ajustes que deben tocar** (cono en la brida, cubo en el buje, arandela, tuerca, pinza en el cuerpo y en el eje, base contra la placa, estator en su tubo, imanes en la campana): todos entre 0 y 0.02 mm.
- **Calidad de malla:** 45 piezas revisadas, ninguna arista no manifold.
- **Peso y CG:** 811 g (antes 793) y CG al 35.4 % de la CMA (antes 37.8 %).
  - El motor pasa de 52 a 58 g, la hélice de 12 a 17.9 g, y el spinner y el adaptador se cuentan por volumen.
  - Para llevar el CG al 28 %, la batería iría 64 mm hacia adelante (antes 82).
- **GLB exterior:** incluye la campana, la base, el eje y los tornillos del motor, que se ven por las tomas y por la rendija detrás del spinner. Deja fuera lo que tapa el cono (adaptador, arandela, tuerca y anillo).
- **Imágenes:** `renders_helice/` (Cycles de 32 muestras): exterior, corte por el plano de simetría con las secciones rellenas, y motor sin capota.

## 0000000000. v12b: skin de film transparente

- **Archivo aparte:** `Extra300_transparente.blend`. Lo genera `ex_skin_transparente.py` a partir de `Extra300.blend`; el modelo base no cambia.
- **Colores:** el mismo esquema, con el blanco cambiado por azul (sRGB 0.08, 0.34, 0.95); el rojo y el negro se conservan.
  - Cada píxel de la decoración se descompone en blanco, rojo y negro y se recompone en azul, rojo y negro. Así los bordes con antialias quedan limpios.
- **Film delgado:**
  - No se refracta como un volumen. El brillo especular sale de Fresnel con IOR 1.55.
  - Transmite el 97 % en la banda de su color y el 42 % fuera de ella. El negro queda como un ahumado del 42 %.
  - Dispersa entre un 3 y un 7 % de luz difusa con su propio color; la parte alta es donde el adhesivo moja la madera (atributo `Pegado`).
- **Qué se ve a través del film:** la estructura (costillas con alivianados, largueros, larguerillos del lomo, cuadernas, servos y cables). La madera pegada se ve teñida del color del film.
- **Se conservan:** el relieve de capas (bordes de adornos y solapes) y la piel de naranja.
- **Sombras:** atraviesan el film con su color. Cycles con 64 rebotes de transparencia.
- **Renders:** `ex_render_transp.py`, 1600×1000 y 40 muestras con OIDN. Siete vistas: tres cuartos frontal, desde arriba y atrás, cola, a contraluz en vuelo desde abajo, planta, y primeros planos del ala y del fuselaje.

## 000000000. Lo nuevo en v12: física del film termorretráctil (MonoKote / UltraCote / Oracover)

**Cómo se comporta el film en un modelo (investigación)**
- **Material:** poliéster (PET) biorientado con un adhesivo pigmentado que se activa con calor. El mismo calor que lo pega lo encoge.
- **Temperaturas:**

| Film | Pega | Encoge |
|---|---|---|
| MonoKote | 102–116 °C | parcial 110–132 °C, máximo 132–177 °C |
| UltraCote | desde 93–104 °C | desde 149 °C, máximo 177 °C |

- **Oracover:**
  - Film de 23 µm, 250 N/mm² de resistencia y 64–109 g/m².
  - Encoge un 5 % en las dos direcciones; el encogimiento cambia un 1 % por cada 10 °C.
- **Mylar** (el mismo PET): módulo de 4.9–5.1 GPa y Poisson 0.38.
- **Experiencia de los constructores:**
  - En un ala de vanos abiertos el film se hunde entre costillas, y es normal (pasa igual en los aviones reales entelados).
  - Si el film se corta con la veta de lado, encoge de adelante hacia atrás y se hunde más entre costillas.
  - Con calor o sol, el film que no se encogió del todo se afloja y se arruga; con la pistola de calor se vuelve a tensar.
  - Se cubre primero abajo y después arriba, con solapes de 3–6 mm y los bordes a favor del viento.

**Modelo físico**
- **Membrana tensa sin rigidez a flexión, en equilibrio** (Laplace anisótropo). Con la superficie del perfil h y la desviación d (positiva hacia afuera):

  T_c·d_xx + T_s·d_ss = −(T_c·h_xx + T_s·h_ss) − p

  con d = 0 donde el film está pegado a madera.
  - Apoyos: listón del borde de ataque, cordones, larguero trasero, costillas W1b–W6 y WS (solo detrás del larguero), A2, diagonales, escuadras, chapa de raíz, borde de fuga interior y, abajo, la tapa del servo.
  - En reposo p = 0: el perfil es convexo y el film se va hacia la recta entre apoyos.
  - Diferencias finitas de 0.5 mm con solución directa. Las diagonales del alerón son apoyos unilaterales (el film solo se apoya si baja hasta ellas).
  - **Validación:** contra la solución de Fourier de un panel rectangular, el error es de 0.00007 mm.
- **Tensión de trabajo:** 8 MPa × 25 µm = 200 N/m. Es una estimación: tensión de encogido más la contracción térmica diferencial PET/balsa al enfriar.
  - Al sol (+35 K), el PET se dilata más que la balsa y la tensión baja 2.3 MPa, hasta 143 N/m. El film bien templado sigue tenso y no cambia de forma en reposo.
- **Vuelo a 72 km/h:**
  - q = 245 Pa, CL 0.189 (793 g y 0.168 m²), α = 2.3°.
  - Cp por teoría lineal: fuentes del espesor más placa plana. Interior a presión estática (Cp 0).
  - La succión del extradós infla el film.
- **Destemplado** (film que no se encogió del todo): 0.5 % de film sobrante y 30 N/m que quedan en la dirección corta de cada panel.
  - Las arrugas siguen la ley de Cerda-Mahadevan, λ = (2π·L·t)^½ / (3(1−ν²)·γ)^¼, con amplitud A = (λ/π)·√ε y un número entero de ondas entre bordes pegados.

**Resultado en el ala** (hundimiento máximo en mm, extradós; el intradós es casi igual)

| Vano | BA–larguero: templado / destemplado / vuelo | Larguero–larguero trasero: templado / destemplado / vuelo |
|---|---|---|
| W1b–W2 (raíz) | 1.50 / 0.65 / 1.38 | 0.55 / 0.54 / 0.45 |
| W2–W3 | 2.62 / 3.26 / 2.41 | 1.36 / 0.90 / 1.07 |
| W3–WS (servo) | — (no hay costilla WS delante del larguero) | 0.12 / 0.26 / 0.10 |
| WS–W4 | 2.24 / 2.85 / 2.07 (vano W3–W4) | 0.93 / 0.67 / 0.76 |
| W4–W5 | 1.96 / 2.43 / 1.83 | 1.17 / 2.16 / 0.97 |
| W5–W6 | 1.61 / 1.98 / 1.52 | 1.05 / 1.72 / 0.90 |

- El vano entre el listón de 3 mm y el larguero es el más hundido: el film va casi recto del uno al otro. Es la clásica cara de ala abierta, y la razón por la que muchos diseños chapan el borde de ataque. El plano no lo chapa.
- En vuelo el extradós se infla 0.1–0.3 mm; el film es más rígido de lo que parece.
- **Destemplado:** arrugas de λ 7.5–25 mm y 0.16–0.61 mm de amplitud. En los vanos donde la tensión queda en envergadura, el film sube hacia la recta entre costillas.
- **Alerones:** vanos de 23 mm de cuerda sobre la parte casi recta del perfil: 0.04 mm templado y arrugas de 0.27 mm (λ 12 mm) destemplado.

**En el modelo**
- `Film_Ala_*` y `Film_Aleron_*` salen de la solución, con anillos en los cantos de cada costilla y quiebres de cuerda en cada apoyo. Antes el hundimiento era una regla a ojo (80 % hacia la recta en mitad del vano).
- **Claves de forma** (también son morph targets en los GLB, para el simulador):
  - `Basis`: templado en reposo.
  - `Destemplado`.
  - `Vuelo_72kmh`.
- **Tapa del servo:** el film del intradós termina en el marco de la tapa, 1.5 mm por dentro (antes la cúpula del servo quedaba a 0.2 mm del film).
- **Atributo `Pegado`** en todos los films: 1 sobre madera, 0 en vanos.
  - Pegado: 35 % del ala, 50 % de los alerones, 49 % del fuselaje y 100 % de la cola (lámina de 4 mm).
  - El material solo es translúcido donde el film está libre: a contraluz se ven las costillas. Donde está pegado, el film copia la veta de la madera.
- **Relieve de capas** (bump de 0.045 mm por capa): bordes de cada adorno, solapes de 6 mm del extradós sobre el intradós (borde de ataque, borde de fuga y puntera) y el del lomo sobre el costado del fuselaje.
- Texturas del film con antialias 3×3: los bordes de los adornos son cortes rectos, sin escalones de píxel.

**Auditoría v12** (`ex_film_audit.py`, `auditoria_film.json`)
- En los tres estados:
  - Estructura del ala y del alerón dentro del film: 0 de 9 570 y 0 de 302 vértices fuera.
  - Film a servo, bancada y gomas: 0.49 mm. Film a cables: 3.3 mm.
- Auditoría general: 0 mm³ de interferencias. Estructura del fuselaje y equipos dentro del film.
- Mandos sin choques en 25 + 7 posiciones. Cuerno de alerón al ala: 1.19 mm.
- Peso y CG sin cambios: 793 g, 37.8 %.

**Fuentes:** fichas de MonoKote (Top Flite) y UltraCote (Hangar 9), ficha técnica de Oracover, ficha de Mylar (DuPont/TAP), foros RCUniverse (vanos abiertos, sol, solapes), Cerda y Mahadevan, *Phys. Rev. Lett.* 90:074302 (2003).

## 00000000. Lo nuevo en v11: servos, mandos, bisagras y su mecánica

**Qué tiene el sistema de mandos**
- **Servos:**
  - Elevador y timón van en la bandeja B1 (X 586), con el eje hacia atrás.
  - Los alerones van en la bahía W3/WS y sacan el brazo por la tapa.
  - Cada servo lleva caja, orejas con gomas, tornillos y cable de 3 hilos.
- **Varillas de elevador y timón:**
  - Cuerda de piano de 1.6 mm dentro de una funda de PTFE de 2.8/1.9 mm. La funda pasa con 0.1 mm de luz por los agujeros de 3 mm de F5–F8 del plano.
  - En el brazo del servo llevan una Z. En el cuerno, una horquilla metálica con pasador y retén de silicona.
- **Alerones:** varilla directa de 1.2 mm (un cuadrilátero articulado: brazo, varilla, cuerno y bisagra).
- **Cuernos:** de nylon, con 3 agujeros sobre la línea de bisagra, base, contraplaca y 2 tornillos con tuerca.
- **Bisagras CA:** 3 por cada mitad del elevador, 4 en el timón y 4 por alerón. Cada una tiene una mitad fija y otra móvil, y dobla sobre el eje.
- **Rig de Blender:**
  - El empty `Mandos` tiene tres propiedades en grados: `elevador_grados` (+ = borde de fuga arriba), `timon_grados` (+ = borde de fuga a la derecha) y `alerones_grados` (+ = alabeo a la derecha).
  - Los drivers resuelven la cinemática exacta de cada canal: la ajusta un polinomio de grado 5, con un error ≤ 0.11°.
  - Las varillas se alargan y acortan (Stretch To) y las horquillas siguen al cuerno.
  - Los topes son los del recorrido mecánico: ±35° en elevador y timón, ±30° en alerones.

**Correcciones tras auditar**
1. **Eje de la bisagra de cola.**
   - Antes estaba en el centro del borde redondeado (X 133.8), dentro del timón, donde una bisagra CA no puede doblar: a 35° la mitad móvil se separaba 1.3 mm de la fija.
   - Ahora el eje está en el centro de la ranura de 1 mm (X 136.0).
   - Timón y elevador llevan bisel en V en el borde de ataque: nariz de 0.7 mm y espesor completo a 2.5 mm del eje.
   - En los alerones el eje también pasa al centro de la ranura.
2. **Alivio del elevador para el timón** (desviación del plano). La fórmula anterior subestimaba el barrido. Ahora sale de la envolvente exacta de la sección del timón girando hasta 35°, con 1.2 mm de luz. Con la ranura del plano, el timón toca el elevador desde unos 9°. El ángulo se ajusta con `TIMON_MAX` en `ex_build.py`.
3. **Muesca del timón para la U del elevador:** de X 131 a 129 (2 mm más honda). Si no, a 35° el timón tocaba el alambre.
4. **Cuernos con la forma que exige el recorrido.** Base, contraplaca, tornillos y borde delantero de la aleta se calculan para pasar a ≥ 0.5 mm de la estructura fija hasta el tope + 3°. La base queda detrás del bisel, apoyada en la cara real. Antes, a tope, el cuerno del timón entraba en el codaste y en la cola del fuselaje, y los de alerón en el larguero trasero.
5. **Cuerno del elevador:** de s 16.5 a 19.5. En 16.5, con el timón a 35° y el elevador a medio recorrido, el timón rozaba su base.
6. **Abrazaderas del patín de cola:** 2 mm más cortas por delante; a tope chocaban con la cola del fuselaje.
7. **Salidas de varilla.** La varilla cruza el costado a 6–8°: con el corte perpendicular de 18 mm atravesaba 10 mm de balsa. Ahora el forro y el film llevan un canal oblicuo que sigue la varilla real. La abertura exterior mide unos 20 mm, como la ranura del plano, y la varilla pivota en ella.
8. **Varillas de 1.2 a 1.6 mm en elevador y timón.** Con 1.2 mm, el tramo libre de 129 mm del elevador pandea con solo 1.3 veces la carga aerodinámica a tope. Con 1.6 mm el margen es de 4 veces.
9. **Agujeros del brazo de servo:** de Ø0.84 a Ø1.7 mm; antes no pasaba la Z.
10. **Topes del control:** antes permitía ±40°, más allá del recorrido mecánico.

**Auditoría v11** (`ex_mandos_audit.py`, mueve el control `Mandos` como lo haría el radio)
- **Choques:** 0 en 25 posiciones de elevador × timón (esquinas incluidas) y en 7 de alerones.
  - Luz mínima timón–elevador: 1.04 mm.
  - Herrajes móviles a estructura fija: 0.7 mm.
  - Cuerno de alerón al ala: 1.49 mm.
- **Varillas y fundas:** no tocan nada salvo su funda, su horquilla y su brazo (comprobado en neutro y en los dos topes). Los brazos de servo dejan 2.48 mm de luz en todo el barrido.
- **Bisagras:** la mitad fija dobla a 0.175 mm del eje (medio espesor) y la móvil a 0.305 mm (0.25 libres más medio espesor). Lo mismo en neutro que a tope: la bisagra gira sin abrirse.
- **Cuernos:** el agujero queda a 0.000 mm de la línea de bisagra. Brazo de 12.5 mm en elevador y timón, y de 17.44 mm en alerones.
- **Cinemática:**
  - Para ±35° de elevador y timón y ±30° de alerón, el servo gira ±47°: fin de carrera al 103–105 %.
  - Diferencial de alerón: 1.1°.
  - Error de longitud de la varilla de alerón en todo el recorrido: 0.013 mm.
- **Física a 72 km/h y a tope** (coeficiente de bisagra 0.6/rad, superficie sin compensar):

| Mando | Momento de bisagra | Par en el servo | Margen con servo de 9 g (1.5 kg·cm) | Fuerza en la varilla |
|---|---|---|---|---|
| Elevador | 0.118 N·m | 0.97 kg·cm | 1.6× | 9.5 N |
| Timón | 0.118 N·m | 0.96 kg·cm | 1.6× | 9.5 N |
| Alerón | 0.044 N·m | 0.31 kg·cm | 4.9× | 2.5 N |

  - **Pandeo de la varilla de elevador** (1.6 mm, 129 mm libres): carga crítica de 38 N, 4 veces la carga aerodinámica y 2.6 veces el empuje de un servo bloqueado. Timón: 16 veces. Alerón: 15 veces.
  - **Recomendación:** para 3D, servos de 2 kg·cm o más en elevador y timón.
- **Auditoría general:**
  - 0 mm³ de interferencias. Estructura, equipos y herrajes interiores dentro del film. Bisagras CA dentro de su superficie.
  - Peso 793 g y CG al 37.8 % de la CMA (antes 784 g y 36.3 %). La diferencia viene de contar las varillas de acero y los herrajes con su masa real. Para llevar el CG al 28 %, la batería iría 82 mm hacia adelante.

**Archivos nuevos**
- `Extra300_mandos_animado.glb`: clip `recorrido_mandos` de 10 s con cada mando a tope y luego combinados. Mueve superficies, brazos de servo, varillas y horquillas.
- `Extra300_exterior.glb`: ahora incluye cuernos, horquillas y varillas exteriores. Los nodos `Pivote_*` son los ejes de bisagra: rotar el nodo mueve la superficie.
- `auditoria_mandos.json` y `mandos_cinematica.json`, dentro del zip de scripts.

## 0000000. Lo nuevo en v10.1: superficies lisas alrededor del canopy (correcciones marcadas por Gius)

**Diagnóstico de la v10** (sobre las zonas marcadas en la imagen v9 vs v10):
- **Trasera:** el lomo junto a la punta del canopy se veía ondulado. Había tres causas:
  - Las facetas del film entre larguerillos desaparecían en solo 6 mm, justo detrás de la punta.
  - El hombro entre la cara inclinada C4-C6 y el costado del lomo era un arco cuyo radio saltaba entre 1.2 y 9 mm.
  - El film tenía solo 18 puntos por cuarto de anillo, con cuerdas de 3–4 mm.
- **Proa:** delante del parabrisas, la cubierta tenía una "rodilla" transversal de unos 3 mm de radio, donde la base del parabrisas (que sube 38°) se encuentra con la escotilla. Se veía como un pliegue diagonal desde la esquina del parabrisas. A través del vidrio, además, el guardasol se veía "arrugado".

**Correcciones**
1. **Lomo:** el tramo recto del plano se nivela en Z 70.5 con un redondeo, y las facetas entre larguerillos se desvanecen a lo largo de 65 mm (X 390–455), sin ondas.
2. **Hombro lomo/cara inclinada:** ahora es una quíntica de Bézier con curvatura nula en sus extremos (G2), en vez del arco de radio variable.
3. **Film:** 216 puntos por anillo (antes 72), refinado junto a la base del canopy y con los vértices sobre la superficie exacta.
4. **Cubierta de cabina → C2:** una sola superelipse generalizada, con curvatura continua. Antes era cubierta plana más esquina elíptica.
5. **Rodilla delante del parabrisas:** la línea central de la cubierta es una spline de suavizado y el radio mínimo pasó de ~3 mm (v10) a ~47 mm. La base del parabrisas queda a ≤ 0.5 mm de la del plano, y la escotilla vuelve a 31.8 desde X 668.
6. **Canopy con piel doble explícita y normales exactas.** La piel interior es la exterior desplazada 0.6 mm según la normal exacta de la superficie, afinada a 0 en la base, donde ambas se sueldan. Sustituye al modificador Solidify, cuya piel interior tenía normales de caras desiguales en las puntas: el vidrio refractaba y reflejaba el interior "arrugado". La malla es cerrada: 0 aristas no manifold.
7. **Guardasol:** el labio apoya en la cubierta real (antes tenía un escalón con aletas). El antirreflejo llega hasta 0.25 mm fuera de la huella, bajo el filete.

**Auditoría v10.1**
- Base de la burbuja al film: p95 0.07 mm, máximo 0.14 mm.
- Filete: 0 de 9 900 vértices bajo el film; 0 de 8 675 dentro de la burbuja.
- Piel de la burbuja: percentil 99 del ángulo entre caras vecinas 5.6°. El máximo, 22°, sigue en una zona de 2 mm junto a la punta trasera, bajo el marco negro.
- Zebra: bandas continuas en el lomo, la cubierta delantera y la burbuja.
- Interferencias 0 mm³. Estructura dentro del film (0 de 24 100 vértices fuera). Casco–canopy 3.46 mm.
- Peso y CG sin cambios: 784 g, 36.3 % de la CMA.

## 000000. v10: canopy integrado al fuselaje (borde, curvas, encastre)

**Diagnóstico de la v9** (cortes de las mallas reales, sombreado de estudio y análisis zebra):
- El marco era una cinta negra sobrepuesta: escalón de 0.47 mm (3.5 mm reales) sobre la burbuja, con el borde dentado.
- Arista viva entre la burbuja y la cubierta en toda la base.
- Punta trasera: escalón de 0.66 mm sobre el lomo, y la arista lomo/cara inclinada C4-C6 quedaba viva justo debajo.
- Hombros traseros: repisa plana con esquina viva junto a las esquinas del canopy (se leía como un valle).
- Parabrisas: terminaba 1.5 mm por encima de la cubierta (hueco en la punta). La cubierta tenía además un escalón de 0.2 mm y una arista en X 656.4, donde se une a la escotilla.
- Pared de la burbuja: pliegue de unos 18° a lo largo de X 478. La burbuja copiaba el pliegue de la cubierta donde la cara inclinada llega a ella.

**Correcciones** (en Blender, sin salir de la forma del plano)
1. **Burbuja lisa recortada contra la cubierta.** La base y el semiancho de cada sección son curvas suavizadas en X. La burbuja nace un poco por debajo de la cubierta y se recorta contra ella, así su pared ya no hereda los pliegues del fuselaje. La huella sigue la del plano (desvío < 0.4 mm). El pliegue de 18° desapareció.
2. **Marco pintado enrasado.** Banda negra de 4 mm medida en 3D desde la base, que envuelve las dos puntas. Su borde es una arista del propio loft (sin cortes posteriores ni triángulos astilla) y está en la misma superficie que el vidrio: 0 mm de escalón.
3. **Filete de unión r 1.6 mm (unos 12 mm reales), por bola rodante.** En cada punto de la base se busca el centro que está a 1.6 mm de la malla del film y de la del canopy (Newton 2D sobre distancias BVH). El arco queda tangente a las dos superficies aunque sean curvas (hombro, punta). 900 de 900 secciones resueltas.
4. **Punta trasera.** La arista lomo/cara se redondea con R 1.5 mm, tangente. La burbuja se carena hasta el lomo y se separa de él con una pendiente mínima de 17°, así nunca queda coplanaria. El hombro del lomo tiene ahora radio continuo (antes cambiaba a saltos del 10 %), con un mínimo de 1.2 mm junto a la punta.
5. **Parabrisas.** Su línea superior baja hasta la cubierta en la punta delantera. La cubierta se une a la escotilla con un redondeo de unos 5 mm, sin escalón ni arista.
6. **Antirreflejo negro mate bajo el parabrisas** (entre el tablero y la punta delantera), como en el avión real.
7. **Film refinado ×16** en una franja de 7 mm alrededor de la base, con los vértices nuevos sobre la superficie exacta. El filete apoya sobre una línea lisa, no sobre las facetas de 1 × 4 mm del loft.
8. **Espesor del canopy sin pinchos.** Antes la piel interior de la punta se proyectaba 15 mm hacia dentro del lomo.

**Auditoría v10**
- Cortes en X 486–645 y en y = 0 / y = 20 (`ex_borde_canopy.py`): el filete es tangente a la cubierta y a la burbuja en todos.
- Métricas sobre las mallas (`ex_borde_metricas.py`):
  - Base de la burbuja al film: p95 0.06 mm, máximo 0.35 mm (en la punta delantera, tapado por el filete).
  - Filete: 0 de 9 900 vértices bajo el film; 4 de 8 650 dentro de la burbuja (≤ 0.10 mm, en las puntas).
  - Piel de la burbuja: el percentil 99 del ángulo entre caras vecinas es 5.9° (facetado normal). El pliegue máximo, 22°, está en una zona de 2 mm junto a la punta trasera, bajo el marco negro.
- Zebra (reflejos): bandas continuas sobre la burbuja y al pasar al fuselaje.
- Interferencias 0 mm³. Estructura del fuselaje dentro del film (0 de 24 078 vértices fuera). Casco–canopy 3.46 mm.
- Peso y CG sin cambios: 784 g, 36.3 % de la CMA.

## 00000. v9: brazos y manos naturales

**Diagnóstico de la v8:** los dedos estaban abiertos en abanico, como garras. Todos flexionaban sobre un mismo eje, así que el puño no encerraba la empuñadura. La muñeca izquierda estaba doblada unos 55° y el pulgar derecho quedaba recto, como señalando.

**Rig real de Blender**
- Ahora hay una armadura de 163 huesos MakeHuman con los pesos de piel originales como grupos de vértices. La pose numpy se pasa exacta a `matrix_basis` (el skinning lineal de Blender coincide con el de numpy a 0.002 mm).
- La malla final la deforma el modificador **Armature con Preserve Volume** (cuaterniones duales), que no adelgaza codos ni muñecas. Encima va un **Corrective Smooth** limitado a las articulaciones: codos, muñecas, hombros y nudillos.
- El rig completo y posable queda en la colección `08_Piloto_Rig_Posable`, excluida por defecto. Se puede activar en Blender para cambiar la pose a mano.

**Pose anatómica**
- **Muñeca:** sigue al antebrazo con extensión y desviación cubital naturales. La pronación y la desviación se eligen juntas para que el puño quede alineado con la empuñadura (inclinada 11° hacia adelante) o con el pomo:
  - Derecha: pronación 2°, desviación cubital 30°.
  - Izquierda: pronación 91°, desviación 10°.
- **Torsión del antebrazo:** se reparte entre los huesos de torsión (15 % / 60 % / 100 %), así la piel no se retuerce.
- **Dedos:**
  - Juntos, con abertura natural (índice +6°, meñique −9°) y arco palmar (anular 6°, meñique 15°).
  - Grosor medido sobre la malla. La palma no entra en el objeto.
  - Al rodear un cilindro, cada dedo flexiona sobre un eje paralelo a él. La flexión se calcula para envolver la empuñadura o el pomo, con la articulación distal acoplada a la media (sinergia real).
  - Mano derecha (MCP / IFP / IFD): índice 18/41/25, medio 30/48/30, anular 24/47/30, meñique −1/36/26.
  - Mano izquierda: índice 50/61/37, medio 35/55/34, anular 31/59/37, meñique 46/63/38.
- **Pulgar:** optimizado con 5 parámetros, sin entrar en el objeto ni en los otros dedos. El derecho apoya sobre el tope de la empuñadura, junto al botón de radio; el izquierdo abraza el pomo por dentro.
- **Mandos más naturales:** la palanca está 0.48 m (reales) por delante del hombro y el gases a la altura de la rodilla, así que los codos quedan junto al cuerpo y los antebrazos casi horizontales. La empuñadura (32 mm reales, algo menos donde la aprietan los dedos) y el pomo (25 mm) se ajustan al hueco real de cada mano, y la palanca de gases sale del puño por el hueco libre.

**Guantes y mangas**
- Guante de cuero satinado (ya no parece goma), con panel acolchado de nudillos y costura perimetral, costuras laterales, correa de muñeca de velcro y lengüeta dorsal.
- La manga lleva lengüeta de velcro en el puño. Un mapa de relieve agrega pliegues recogidos sobre el guante y pliegues diagonales en el codo, que convergen en el pliegue interno.

**Auditoría v9**
- Interferencias: 0 mm³ en fuselaje, ala, cabina y capota.
- Piloto: ningún vértice dentro de empuñadura, botón, pomos, palancas del cuadrante, asiento, paracaídas, paredes, tubos, casco ni cabecero. Queda a 0.1 mm de paredes y tubos.
- Holguras: casco–canopy 3.46 mm, casco–cabecero 1.48 mm.
- Peso y CG sin cambios: 784 g, 36.3 % de la CMA.

## 0000. v8: piloto y cabina interior realistas

**Piloto.** Ya no es un muñeco de cilindros: es una malla humana real (MakeHuman, licencia CC0) con forma de hombre adulto de 1.76 m, esqueleto de 163 huesos y pesos de piel originales.
- Escala 1:7.5, la misma del avión: el casco mide 36 × 31 mm (27 × 23 cm reales).
- Sentado con el respaldo a 20°, paralelo a la cara inclinada C4 del plano.
- Brazos resueltos con cinemática inversa: la mano derecha cierra el puño en la palanca y la izquierda va en el acelerador. El hueco real de cada puño se midió (cilindro y esfera inscritos) y la empuñadura y el pomo se dimensionaron con él: empuñadura de 3.4 mm (26 mm reales) y pomo de 4.0 mm (30 mm reales).
- Traje Nomex azul noche pintado sobre el UV de la malla: cremallera central, bolsillos pectorales con cierre, placa de nombre de cuero con bordado dorado, parches en los hombros. Guantes de cuero negro y piel con labios.

**Casco** (tipo jet, como el HGU-55):
- Carcasa ajustada a la cabeza con 3.3 mm de casco y forro (unos 25 mm reales) y copas de auriculares.
- Abertura de la cara con esquinas redondeadas y borde de goma continuo.
- Visera de humo iridiscente que libra la nariz por al menos 2.2 mm, cubre-visera rojo con traba central y pivotes.
- Pintura blanca con franja roja y filetes negros.
- Barbiquejo, micrófono de brazo frente a la boca y cable de intercomunicador.

**Cabina**
- **Tina termoformada** (ABS de 0.6 mm) que baja hasta Z −15 entre F5 y F3. Su fondo se calculó como un campo de alturas que pasa a ≥ 1.5 mm de varillas, fundas, servos y antenas, y forma una consola central limpia sobre las varillas. La antena 1 del receptor se reubicó por debajo. La tina sale con la escotilla: cabe entre los largueros superiores y delante de F5.
- **Tablero** de un Extra 300 acrobático, con esferas dibujadas:
  - Velocímetro en nudos (arco verde hasta 158 KTS, rojo en 220), altímetro con ventana de Kollsman, acelerómetro ±10 G con agujas de memoria y tacómetro.
  - MP/FF, aceite, combustible y CHT/EGT.
  - Radio COM y transpondedor con pantallas, interruptores rotulados, llave de magnetos, breakers, guarda roja de humo y placas.
  - Vidrios en cada instrumento, guardasol de gamuza con labio y brújula sobre el guardasol.
- **Palancas**
  - Palanca recta y alta con bota de cuero, empuñadura inclinada y botón de radio bajo el pulgar.
  - Cuadrante en la pared izquierda: gases (negro), paso (azul) y mezcla (rojo).
- **Bastidor de tubos de acero** a la vista en los costados, como en el Extra real.
- **Asiento y arneses**
  - Concha de carbono, paracaídas de respaldo y cabecero de cuero a 1.5 mm de la nuca del casco.
  - Arnés Hooker rojo con trinquetes y arnés del paracaídas con cincha pectoral, hebilla y manija roja de apertura.

**Decisión de escala (importante).** Un piloto real sentado mide ~0.9 m del asiento al casco: a 1:7.5 son 115 mm. Del fondo de la tina al canopy hay unos 90 mm, y debajo de la tina van servos, varillas y batería según el plano. Por eso el cuerpo tiene proporciones reales y se recorta en el fondo de la tina, como en un avión real visto desde fuera. Se ven cabeza, hombros, torso, brazos, manos, palanca y tablero; caderas y piernas quedan bajo el piso.

**Auditoría v8**
- Interferencias: 0 mm³ en fuselaje, ala, cabina y capota. La tina queda a 2.41 mm de los obstáculos más cercanos.
- Piloto contra sólidos (palanca, pomo, asiento, paracaídas, paredes, tubos, casco, cabecero): ningún vértice dentro. El piloto queda a 0.42 mm de paredes y tubos.
- Holguras: casco–canopy 3.46 mm, casco–cabecero 1.48 mm.
- Peso estimado: 784 g (antes 761 g; +23 g por la tina, el tablero y el piloto). CG al 36.3 % de la CMA, porque todo eso queda detrás del CG. Para volver al 28 % la batería tendría que ir 69 mm hacia adelante, o habría que aligerar: una tina de PETG de 0.5 mm y un piloto de espuma hueca.

**Créditos.** La malla humana, el esqueleto y los pesos son de MakeHuman (makehumancommunity.org), con licencia CC0. Van en `assets/makehuman/` dentro del zip de scripts.

## 000. v7: canopy fluido y encastre continuo con el fuselaje

**Cómo lo evalué.**
1. **Peines de curvatura** de las curvas guía del plano: línea superior del canopy, su base, su huella y el perfil del fuselaje (`ex_fluidez.py`).
2. **Continuidad de superficie:** giro de las normales por milímetro en el canopy y alrededor de la cabina.
3. **Bandas de reflexión (zebra)** en Blender, a 4 muestras: muestran cualquier quiebre de tangente o de curvatura.
4. **Cortes reales** de la malla.

**Qué estaba mal y cómo quedó**

| Elemento | Antes (v6) | Ahora (v7) |
|---|---|---|
| Huella del canopy (vista superior) | Spline que ondulaba (concavidad en X 497–516) y puntas no tangentes | Suavizado gaussiano que conserva la convexidad, más una spline periódica de 5.º grado: 9 extremos de curvatura y desvío ≤ 0.7 mm del plano |
| Línea superior del canopy | Salto de curvatura en X 628 (vértice del dibujo) | Spline de suavizado: curvatura de un solo signo, 5 extremos y desvío ≤ 0.21 mm |
| Cubierta junto al canopy | Plana hasta X 662 y luego abombada de golpe hasta C2 | Se abomba progresivamente de X 575 hasta C2 (698.6) y pasa **exactamente** por la base del canopy del plano (desvío 0.07 mm). El parabrisas apoya en una cubierta que sube y se curva, como en las fotos |
| Base del canopy | Apoyada en la cubierta | Apoyada en la superficie real del fuselaje en toda la vuelta (0.05 mm): cubierta, hombros, cara C4–C6 y lomo |
| Costados del canopy | Verticales en la base | Caída hacia adentro de unos 15°; ángulo canopy/cubierta entre 56° y 77°, tapado por la cinta negra |
| Cara C4–C6 con la cubierta | Escalón de 0.8 mm con rampa (X 478.3–484) | La cara llega a la cubierta justo en Z = 22.0 (X 478.0), sin escalón |
| Sombreado del film | Ángulo de 20°: líneas duras en los cantos redondeados | 48°: suave, salvo los pliegues reales |

**Resultado zebra**
- **Canopy:** bandas elípticas concéntricas y continuas en toda la burbuja, sin quiebres.
- **Fuselaje:** solo hay cambios de curvatura donde el plano los tiene:
  - el radio de unos 6 mm del canto de la escotilla C2;
  - la quilla del chaflán inferior;
  - la punta del parabrisas, donde la cubierta pasa de subir a quedar plana en 31.7 (está bajo la cinta).

**Auditoría**
- Interferencias: 0 mm³ en cabina, capota, fuselaje y ala.
- Holguras:
  - El guante izquierdo queda a 3.1 mm del canopy y el casco a 3.9 mm del cabecero.
  - Spinner–capota: 1.8 mm. Hélice–capota: 3.3 mm.
- Formadores: las secciones siguen igual (IoU de 0.947 a 0.985).

## 00. v6: cabina, canopy, piloto y capota

**Fuentes.** Vector del plano: vista lateral (contornos 183 del canopy, 181/384 de la cara C4–C6, 4 de la capota, 153/154 de los refuerzos de los tornillos y 2 del spinner) y vista superior (contorno 1262 de la huella del canopy). Fotos de referencia: tus 4 fotos más una búsqueda de Extras RC y del Extra 300S real.

**Canopy (PETG termoformado de 0.6 mm)**
- **Forma.** Es un campo de alturas sobre la huella exacta de la vista superior. La línea superior sale de la vista lateral, y la base se apoya en la superficie real del fuselaje: en la cubierta de cabina, en la cara inclinada C4–C6 detrás y en el lomo en la punta trasera. La sección es una burbuja con caída vertical en la base.
- **Comparación con el plano.** Sobre la vista lateral coincide con la línea "vac formed canopy". Sobre la vista superior, la huella coincide con el óvalo del plano.
- **Encaje.** Una cinta negra de 4.5 mm sobre la base de pegado, en los lados, el parabrisas y el labio trasero sobre C4, tapa la unión. El material ahora es transparente con un tinte leve (antes era oscuro y no dejaba ver el interior).

**Lomo y cabina**
- **El lomo termina en una cara inclinada,** como dibuja el plano (481.2/13.2 → 460.1/71.2). Antes caía en pendiente redondeada. Debajo van C4 (cabecero, con aligeramiento), C5 y C6, de 3 mm cada una.
- **Escotilla.** Va de una pieza de 479 a 786, como en el plano: canopy más tapa de batería. La junta del riel en Z = 13.2 y el frente inclinado están marcados en el film, con dos tornillos por lado.
- **Interior.**
  - La abertura del film sigue la huella del canopy menos 2 mm.
  - Tina oscura: piso a Z = 16 y paredes.
  - Tablero pegado a C3 (X = 611.5), con 7 instrumentos y su guardasol negro bajo el parabrisas.
  - Palanca, gases y almohadilla del cabecero sobre C4.

**Piloto (≈1:7.5)**
- Hombros de 59 mm y casco de 35 mm, blanco con franja roja, abertura de la cara y visera espejada.
- Arnés de 4 puntos con hebilla.
- Brazos: la mano derecha en la palanca y la izquierda en los gases.
- Piernas hacia el tablero y asiento.
- Holguras: casco a 3.7 mm del canopy y a 3.9 mm del cabecero.

**Capota**
- **Encaje.** Es una carcasa de 0.9 mm que se monta sobre la caja de la nariz desde X = 785.8 (plano), queda 1 mm sobre el fuselaje en el borde trasero y se funde con la forma del plano hacia adelante. Queda a 0.1 mm del film.
- **Tornillos.** Dos por lado en X = 792.6 (Z 4.35 y −27.25), sobre los refuerzos de 2 mm del plano, que también se modelaron.
- **Frente cerrado.**
  - Abertura de Ø39.8 para el spinner del plano (Ø38.6, que antes era Ø40).
  - Dos tomas de aire a los lados con sus conductos, como el Extra real.
  - Salida de aire inferior detrás del motor.
- **Holguras.** Spinner–capota 1.8 mm, motor–capota 3.0 mm y hélice–capota 3.3 mm. Para lograr la última, el cubo de la hélice se adelantó 5 mm dentro del spinner.

## 0. v5: ala construida con las plantillas del plano

Extraje del vector de la hoja 2 las costillas W1, W2, W3, WS, W4, W5 y W6, con su contorno, sus alivianados y las ranuras de cada pieza que las atraviesa. Después corté la malla del ala en cada costilla y la superpuse a la plantilla (`ex_cortes_ala.py`).

- **Espesor del ala.** El perfil único que tenía (medido en W1) dejaba el ala hasta 1.5 mm más delgada que las costillas del plano en W2–W3. Las plantillas tienen un t/c del 13.1 % en W2–W3 que baja al 12.6 % en W6. Ahora el espesor sigue cada costilla, con un factor por envergadura (1.055 en W2, 1.050 en W3, 1.042 en W4, 1.023 en W5 y 1.021 en W6). La cara interior del film queda entre 0.02 y 0.20 mm por encima de cada costilla (antes quedaba hasta 0.73 mm por debajo).

| Costilla | Film − costilla, v4 (media / peor) | **v5 (media / rango)** |
|---|---|---|
| W2 | −0.50 / −0.73 mm | **+0.08 / +0.02…+0.20** |
| W3 | −0.41 / −0.61 | **+0.06 / +0.01…+0.17** |
| W4 | −0.24 / −0.36 | **+0.11 / +0.06…+0.19** |
| W5 | −0.10 / −0.18 | **+0.07 / +0.03…+0.14** |
| W6 | −0.03 / −0.07 | **+0.10 / +0.03…+0.16** |

- **Costillas.** Son la plantilla del plano recortada al perfil, con sus alivianados reales. En W2 lleva además el refuerzo del tubo, y en W1 el pasacables y el agujero del pasador. WS es parcial: empieza 6.2 mm delante del cordón, como en el plano.
- **Larguero principal.**
  - Antes era una tira de 6.2 mm. Ahora son cordones de 3 × 3 con el borde delantero en la línea que dibuja la vista superior (tira 1418), y coinciden con las ranuras de W2–W6 con un error de 0.1 mm.
  - El alma es de 2 mm y va **delante** de los cordones. Junto al tubo (s < 120) se interrumpe por arriba y por abajo, como en W2.
- **Borde de ataque:** listón de 3 mm (las costillas del plano empiezan a 3 mm). **Larguero trasero:** 3.1 mm, a 0.2 mm de la bisagra.
  - La vista superior dibuja estos miembros unos 2 mm más anchos (5 mm cada uno). Seguí las plantillas de las costillas, porque son las piezas de corte.
- **Servo de alerón.** Lo moví a la bahía de W3/WS: X = 647.7 (antes 638.5) y Z −10.8…+7.1. El eje queda atrás, saliendo por abajo. La bancada es la del plano: placa de ply horizontal con ventana más una placa vertical detrás, y las dos pasan por las ranuras de W3 y WS. La tapa inferior se desplazó con el servo.
- **W1b (3 mm).** No tiene plantilla, así que la generé con el perfil, con ranuras para los cordones, el alma, el larguero trasero y el tubo.
- **Auditoría nueva:** el volumen de intersección se mide con booleana EXACT, así se distingue una junta pegada (contacto) de una penetración real. Resultado: **0 mm³ en ala y fuselaje** (38 contactos de juntas).
- Además: renombré los largueros del fuselaje a `Larguero_Fus_*`, porque chocaban con los nombres de los del ala.

## 1. v4: medidas tomadas del vector del PDF

Hasta v3 medía escaneando píxeles. Ahora leo los trazos vectoriales del PDF (`pdftocairo -svg`), así que los contornos son exactos (±0.05 mm).

- **Referencia común entre hojas.** En la hoja 2, todos los formadores tienen el borde superior de los costados en y = 92.3. En la vista lateral, esa línea es el larguero superior, Z = 13.2. Cotejé los 8 formadores: los fondos coinciden con la vista lateral con un error de ±0.3 mm (salvo F2).
- **Vista superior.** Los costados son rectos, con un quiebre en F5 (X = 483.7). Semiancho: 4.0 en la cola, 42.4 en F5 y 61.45 en F1. El modelo estaba 1–2 mm angosto en la zona media; ya está corregido.
- **Fondo.** Es recto de 137.2/−22.9 a 698.1/−74.8 y de ahí sube a F1. El quiebre en F2 quedaba suavizado 1.1 mm; ya está corregido.
- **Capota.** Copié la vista lateral y la superior del contorno del capot. El modelo estaba 1–2 mm bajo y angosto.
- **Cubierta bajo el canopy.** Ahora sigue la base del canopy del plano (21.9 que sube a 31.7 en el parabrisas); antes estaba 2 mm alta. La línea superior del canopy también es la del plano.

## 2. Análisis de secciones del fuselaje (formadores del plano contra el modelo)

La sección del fuselaje era una superelipse genérica con el fondo redondeado. El plano dibuja otra cosa: una caja con costados verticales, un lomo elíptico sobre Z = 13.2 y **chaflanes inferiores** que crecen de la cola hacia el morro. Ajusté esas esquinas por mínimos cuadrados con los 8 formadores; el error queda por debajo de 0.6 mm.

| Formador | X | Chaflán (alto × ancho) | IoU v3 | **IoU v4** |
|---|---|---|---|---|
| F1 | 787.0 | 24.9 × 36.4 (redondo) | 0.945 | **0.972** |
| F2 | 698.6 | 21.2 × 23.5 (redondo) | 0.871 | **0.947** |
| F3 | 611.5 | 20.5 × 28.0 | 0.915 | **0.973** |
| F4 | 553.6 | 13.3 × 18.5 | 0.860 | **0.953** |
| F5 | 483.0 | 13.5 × 20.0 | 0.890 | **0.985** |
| F6 | 411.0 | 9.0 × 13.0 | 0.901 | **0.961** |
| F7 | 324.0 | 6.8 × 6.8 | 0.907 | **0.950** |
| F8 | 237.5 | casi recto | 0.904 | **0.952** |

- **Lomo (F6–F8).** El arco es elíptico (q ≈ 2.15) y arranca en Z = 13.2. Los larguerillos quedan a las alturas de la vista lateral: el inferior en Z 22→29 y el medio en 33→53. El film va facetado entre ellos.
- **Diferencia que no pude resolver:** el dibujo de F2 es 4 mm más ancho y 1.5 mm más bajo que las vistas lateral y superior. Seguí las vistas de montaje y escalé el dibujo de F2 (3.4 %) para que encaje.

## 3. Estructura interna construida desde el plano

- **Formadores F1–F8, C2 y C3.** Usan el contorno y los alivianados del vector, recortados al interior del forro. Llevan muescas para los largueros (3 × 3) y para los larguerillos del lomo. Los agujeros de F1 que aparecían en el vector son una capa tapada del dibujo, así que F1 queda macizo, como se ve impreso.
- **Largueros.** El superior va bajo la línea Z = 13.2 y el inferior sobre la quilla, los dos contra el forro de 2 mm, como en los dibujos de los formadores.
- **Varillas.** El plano dibuja los formadores vistos desde atrás, así que espejé el eje y. Las varillas pasan por los agujeros de guía:
  - **Elevador:** F5 (−9.0, 0.4), F6 y F7 (−6.8, 8.2), y sale en X = 265.
  - **Timón:** F5 (6.9, −3.1), F6 (6.8, 1.7), F7 (0.3, −2.1) y F8 (−5.8, −8.4), y sale en X = 200.
  - Las trayectorias se calculan con PCHIP en función de X, así que no hacen bucles y cruzan cada formador en línea recta.
- **Servos.** Siguen en fila a ±18 y 0, como en la vista superior. Corregí el eje de salida, que ahora mira hacia atrás como en el plano. El servo del elevador va a la derecha y el del timón al centro, para que sus varillas no se crucen.
- **Herramientas nuevas:**
  - `ex_cortes.py`: hace cortes reales de la malla en cualquier X, sin renderizar.
  - `ex_secciones.py`: compara el modelo con los formadores del plano (IoU y diferencia de semiancho por altura).
  - Nueva comprobación de **interferencias internas** (BVH) en la auditoría.

## 4. Resultados de la auditoría (v7)

- **Medidas:**
  - Envergadura 1029 mm, largo 864.3 mm (plano: 864), hélice 9".
  - Cuerda en W2: 217.0 mm. Rueda Ø53.2 mm y trocha 196.6 mm.
- **Estructura dentro del entelado:** fuselaje (con C4–C6), ala, alerones, equipos y cola con 0 vértices fuera. Solo el timón asoma 0.17 mm (viene de antes).
- **Interferencias (volumen real):**
  - Fuselaje: 0 mm³.
  - Ala: 0 mm³.
  - Cabina y capota: 0 mm³ (canopy, marco, capota, C4–C6, tina, tablero, guardasol, cabecero y refuerzos contra toda la estructura y los equipos).
- **Mandos:** alerones y elevador llegan a ±25°. El timón sigue limitado a ±9° por la escotadura del plano; con `ESCOTADURA_TIMON_AMPLIA` llega a ±30°.
- **Peso y CG:**

| Láminas de cola | Peso | CG |
|---|---|---|
| Balsa media (150 kg/m³) | 761 g | 34.9 % de la CMA |
| **Balsa liviana (≈100 kg/m³)** | **749 g (plano: 750)** | **30.4 % de la CMA (X = 665, sobre el tubo)** |
