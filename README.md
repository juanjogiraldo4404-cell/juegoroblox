# Ascenso Titán

Simulador de entrenamiento para Roblox escrito en Luau con estructura [Rojo](https://rojo.space). Este repositorio contiene las **Fases 1 a 7** (juego completo; solo faltan los pasos manuales de la sección "TODO del usuario").

## Estructura

```
default.project.json
src/
  shared/   -> ReplicatedStorage/Shared (Config, NumberFormat, Remotes)
  server/   -> ServerScriptService/Server (Main.server.lua, Services/)
  client/   -> StarterPlayer/StarterPlayerScripts/Client (Main.client.lua, Ambience, BossAnimator, UI/)
assets/
  sounds/   -> mp3 para subir a Roblox (no se sincronizan con Rojo)
```

## Instalación de Rojo

1. Instala el plugin de Rojo en Roblox Studio (Toolbox o https://rojo.space/docs/installation/).
2. Instala la CLI, por ejemplo con [Aftman](https://github.com/LPGhatguy/aftman) o [Rokit](https://github.com/rojo-rbx/rokit):
   ```
   rokit add rojo-rbx/rojo
   ```
   o con Cargo: `cargo install rojo`.

## Uso

```
cd ascenso-titan
rojo serve
```

Abre un lugar vacío en Studio, pulsa **Rojo > Connect** en el plugin (puerto 34872 por defecto) y los scripts se sincronizarán.

## Activar la API de DataStore en Studio

1. Publica el lugar (File > Publish to Roblox).
2. Game Settings > Security > activa **Enable Studio Access to API Services**.

Sin esto, en Studio el juego usa un perfil temporal que no se guarda.

## Fase 1 (implementada)

- Entrenar con botón o clic/tap en pantalla; servidor autoritativo con rate limit (0.15 s).
- Fuerza y Monedas con leaderstats, HUD formateado (1K, 1M, 1B...) y números flotantes.
- Datos con DataStore: reintentos, autosave 60 s, guardado al salir/cerrar, session lock con `UpdateAsync` y migración por versión.
- Config preparada para rarezas, boosts y rebirth.

## Fase 2 (implementada; ver cambios de diseño en la Fase 3)

- **Zonas** (Config.Zones): Playa, Selva (1K), Volcán (50K), Glaciar (1M), Cielo (50M) y Espacio (1B + 1 rebirth), alineadas en el eje X. `ZoneService` genera el mapa si no existe `Workspace.Zones` (ver "Mapa en línea recta"). Las máquinas de zona de esta fase se ELIMINARON (ver más abajo).
- **Acceso validado en servidor:** al tocar una zona sin cumplir el requisito se devuelve al jugador a la zona anterior con aviso; al cumplirlo por primera vez se desbloquea y se notifica.
- ~~Máquinas de zona~~ (eliminadas): la única máquina es la personal de la parcela.
- **Teletransporte** a zonas desbloqueadas desde el botón "Zonas" del HUD; notificaciones tipo toast.
- **Boosts que se pausan al salir:** `data.Boosts[nombre]` guarda segundos restantes; `BoostService` descuenta solo con el jugador conectado. El HUD muestra el contador mm:ss.
- Datos en versión 3 (migraciones: boosts a segundos restantes, zonas/máquinas).

## Fase 3 (implementada) - Jefes, botín y cinemáticas

Cambios de diseño respecto a la Fase 2:
- **Zonas libres:** no hay muros ni validación por `Touched`. Se puede caminar por todo el mapa; el reto es que cada jefe es mucho más fuerte. Una zona se **descubre** al derrotar al jefe de la anterior (Playa siempre) y el panel Zonas permite teletransportarse solo a zonas descubiertas. `RecommendedStrength` es solo informativa.
- **Entrenar da solo Fuerza.** Las monedas salen únicamente de los objetos colocados en la parcela.

Flujo de juego: **el jefe suelta un objeto -> se guarda en la parcela (`PlotItems`; se coloca solo si hay hueco, si no va al almacén) -> los objetos colocados generan el dinero/s** (`IncomeService`, cada segundo y solo con el jugador conectado).

- **Jefes** (`BossService`, `Config.Bosses`): Cangrejo Rey, Gorila Ancestral, Golem de Lava, Yeti Eterno, Fénix Tormenta y Titán Estelar, con vida 1K, 8K, 64K, 512K, 4M y 32M (x8 por zona), daño creciente a jugadores cercanos y reaparición a los 60 s (todos). Modelo generado por código con cartel de nombre y barra de vida. Un mapa propio puede indicar la posición con una BasePart `BossSpawn` en la carpeta de zona.
- **Ataque:** botón ATACAR (o tecla F, mantener pulsado) cerca del jefe. También con clic/tap sobre el jefe. La distancia se mide al **borde de la Part `Hitbox`** del jefe (`shared/BossRange.lua`), alcance 18 (+6 de tolerancia); más lejos aparece el botón gris "ACÉRCATE" y un aviso. Daño = Fuerza x 0.2 (mínimo 5) con número flotante, destello y sonido `BossHit` (`Config.BossCombat`).
- **Botín:** al morir el jefe, una tirada por jugador que hizo >= 10% del daño (si nadie llega, el que más). Rarezas 60/25/10/4/0.9/0.1 %; con `LuckX2` se duplican Épico, Legendario, Mítico y Secreto y la diferencia se resta de Común. Dinero/s del objeto = `MoneyBase` de la zona x multiplicador de rareza (1/5/25/150/1000/10000). Cada jefe tiene 2-3 objetos temáticos por rareza. Solo el **Secreto** se anuncia a todo el servidor (el Mítico mantiene su cinemática, pero no anuncia).
- **Parcela (provisional):** `Config.Plot.BaseSlots = 6` objetos colocados. Panel "Inventario" con Colocados / Almacén, botones Colocar/Quitar, dinero/s total y colores por rareza. El HUD muestra el dinero/s.
- **Cinemáticas** (`src/client/Cinematics.lua`, Remote `LootCinematic`): Común y Raro **no tienen cinemática**, solo un aviso (toast) con el color de rareza. Épico (3 s: pantalla oscura, cámara que se acerca, partículas moradas, texto con escala), Legendario (4.5 s: órbita, rayos dorados, temblor, letras doradas), Mítico (6 s: cámara lenta simulada, aura roja/rosa, la pantalla se rompe en fragmentos) y Secreto (8 s: todo lo anterior + arcoíris, cuatro planos de cámara, desenfoque y anuncio global). Usan TweenService y efectos de Lighting que se limpian siempre, desactivan los controles y se encolan.
- **Sonidos:** ver la sección "Sonidos" más abajo.
- **Datos en versión 4:** `UnlockedZones` pasa a `DiscoveredZones`; inventario (`{[Uid] = {Uid, ItemId, Rarity, ZoneId}}`) y `PlotItems`.

### Notas de economía

- Dinero/s de un objeto = `MoneyBase` (1, 10, 100, 1K, 10K, 100K por zona) x rareza.
- La fuerza ya no depende de máquinas de zona: el multiplicador sale de la máquina personal de la parcela (ver "Economía de la máquina personal").
- La vida de los jefes (y la fuerza recomendada) sube x8 por zona y el dinero/s x10.

## Fase 4 (implementada) - Parcela visual y Rebirth

- **Parcelas** (`PlotService`): 4 parcelas en la "Base" (2 a cada lado del camino recto, enfrentadas), generadas por código si no existe `Workspace.Plots`. Se asigna una libre al entrar (con cartel "Parcela de <nombre>") y se libera al salir (servidores de 4 jugadores, `Config.Plot.Count = 4`; con más, los extra no tienen parcela). Un mapa propio puede usar `Workspace.Plots/<modelo>` con una BasePart `Floor` (frente = +Z local).
- **Pedestales** = espacios (6 + 2 por rebirth). Cada objeto colocado aparece sobre su pedestal como un modelo simple (forma, material y color por rareza en `Config.PlotVisuals`), con cartel de nombre y "$X/s"; Épico o superior añade partículas y PointLight. Colocar/quitar en el Inventario actualiza los pedestales; cada objeto conserva su pedestal mientras siga colocado.
- **Crecimiento:** cada 5 rebirths el lado de la parcela crece 5 studs (60 -> máximo 68; la entrada se queda fija junto al camino).
- **Mi parcela:** botón en el panel Zonas que teletransporta a tu parcela.
- **Vender:** en el Almacén, botón "Vender $X" (dinero/s x 60) con confirmación. Solo objetos no colocados; validado en servidor.
- **Rebirth** (`RebirthService`, panel "Rebirth"): el rebirth n requiere monedas >= 10K x 2.5^n, fuerza >= 2.5K x 4^n y haber derrotado al jefe de la zona de índice min(n+1, 6) (`data.BossesDefeated`). Reinicia Fuerza, Monedas y el nivel de la máquina personal; mantiene objetos, inventario, zonas descubiertas y mascotas; suma +1 Rebirths (multiplicador de fuerza permanente 1 + 0.5 x n) y +2 espacios. Todo se valida en el servidor; el cliente muestra los requisitos con check/cruz, la recompensa y una confirmación, y reproduce una cinemática corta con el sonido Rebirth.
- `leaderstats` incluye Rebirths. Datos en **versión 5** (migración: `BossesDefeated` se deduce de las zonas descubiertas).

## Fase 5 (implementada) - Intercambios

- **Requisito:** ambos jugadores con `Rebirths >= Config.Trade.MinRebirths` (1). El botón "Intercambiar" del HUD aparece bloqueado (con candado y el motivo al pulsarlo) y en la lista cada jugador muestra por qué no se le puede solicitar; el servidor rechaza igualmente.
- **Solicitudes** (`TradeService`, remote `TradeRequest`): desde la lista de jugadores del panel. Caducan a los 30 s, cooldown de 5 s por jugador y máximo 6 solicitudes por minuto. El receptor ve un aviso con Aceptar/Rechazar.
- **Ventana:** cada uno añade/quita objetos de SU inventario (máx. 8 por lado; solo objetos, sin monedas). Dos columnas (tu oferta / su oferta) con color de rareza, dinero/s y total, y tu inventario para añadir.
- **Aceptar -> cuenta atrás de 5 s -> Confirmar:** cuando ambos aceptan empieza la cuenta; cualquier cambio de oferta (o quitar la aceptación) cancela aceptaciones y cuenta. Después ambos deben pulsar Confirmar.
- **Ejecución atómica:** revalida conexión, rebirths y que cada Uid siga en su inventario sin duplicados; quita de la parcela lo que estuviera colocado, mueve los objetos conservando el Uid, recoloca automáticamente si hay hueco, guarda ambos perfiles al instante (`DataService.saveNow`) y registra el trade en el DataStore `TradeLog` (si falla, `print` con el JSON). Parcela, ingresos e inventario se actualizan solos.
- **Bloqueo:** mientras un jugador está en un intercambio no puede vender ni hacer rebirth (`TradeLock`). Se cancela si alguien sale, muere o pulsa Cancelar.
- **Historial:** últimos 20 trades en `data.TradeHistory` (pestaña Historial). Datos en **versión 6**.

## Fase 6 (implementada) - Tienda y monetización

**Developer Products** (`Config.Products`, ids en `0` hasta que los crees): Poción x2 Fuerza y x2 Suerte de 15 / 30 / 60 min a 49 / 89 / 159 R$.
- `MonetizationService` implementa `MarketplaceService.ProcessReceipt`: **idempotente** (guarda los últimos 100 `PurchaseId` en `data.ProcessedReceipts`), devuelve `NotProcessedYet` si el jugador o su perfil no están cargados, concede con `BoostService.addBoost` (suma tiempo), registra el recibo y **guarda (`DataService.saveNow`) antes de devolver `PurchaseGranted`**. Si el guardado falla devuelve `NotProcessedYet`; el reintento no vuelve a conceder, solo repite el guardado. El tiempo de las pociones solo corre con el jugador conectado.

**Game Passes** (`Config.Passes`, ids en `0`), gestionados por `PassService` (caché de `UserOwnsGamePassAsync` al entrar + `PromptGamePassPurchaseFinished`):
- **Auto-entrenar:** el servidor entrena solo con el mismo rate limit que el clic manual (`doTrain` compartido). Toggle en el HUD (solo visible con el pase; el estado se guarda en `data.Settings.AutoTrain`).
- **x2 Dinero:** multiplica el dinero/s en `IncomeService.getIncomePerSecond(player, data)` (lo que se paga y se muestra).
- **+4 Espacios de parcela:** `IncomeService.getSlots(player, data)` suma base + rebirths + pase; lo usan Inventario, PlotService (pedestales) y TradeService.
- **Suerte+:** x1.5 a las rarezas Épico o superior; se multiplica con la Poción x2 Suerte (x3 en total) en `Config.getRarityChances(luck, luckPlus)`.

**Tienda** (`ShopPanel`, botón "Tienda" arriba a la derecha): pestañas Pociones (con el tiempo activo de cada poción en vivo) y Pases. Los botones llaman a `PromptProductPurchase` / `PromptGamePassPurchase`; con id 0 el botón muestra "Próximamente" y está desactivado.

## Fase 7 (implementada) - Retención

- **Recompensa diaria** (`DailyService`): racha de 7 días (`Config.Retention.Daily`), una vez por día UTC. Las monedas son `MoneyBase` de la zona más alta descubierta x `CoinsScale` (escalan con el progreso); el día 7 añade una Poción x2 Fuerza de 5 min. Si pasan más de 48 h desde el último cobro, la racha vuelve al día 1; tras el día 7 el ciclo empieza de nuevo.
- **Tiempo jugado** (`PlaytimeService`): reclamables a los 5, 15, 30 y 60 min de la sesión (no se guardan; se reinician al entrar).
- **Códigos** (`CodeService`, Remote `RedeemCode`): `Config.Retention.Codes = { CODIGO = { Reward, Expires? } }`. Una vez por jugador (`data.RedeemedCodes`), sin distinguir mayúsculas, con cooldown. Incluidos: `LANZAMIENTO` (Poción x2 Suerte 10 min) y `TITAN` (monedas = MoneyBase x 1000).
- **Misiones diarias** (`MissionService`): 3 distintas al azar del pool `Config.Retention.Missions` (entrenar N veces, derrotar N jefes, conseguir un Épico+, colocar objetos), con progreso y recompensa; se renuevan cada día UTC. El progreso llega por el bus `Events.lua`.
- **Panel "Recompensas"** (botón arriba a la derecha, con aviso "(!)" si hay algo que cobrar): pestañas Diaria, Tiempo, Misiones y Códigos.
- **Clasificaciones globales** (`LeaderboardService`, OrderedDataStore): Fuerza máxima total (`data.MaxStrength`, no se pierde al hacer rebirth), Rebirths y Dinero/s. Se escribe y se lee cada 180 s (`Config.Leaderboards.UpdateInterval`). Tableros físicos con `SurfaceGui` (top 10) generados junto a las parcelas (extremo de la Base donde empieza el camino, mirando al camino); para usar los tuyos crea `Workspace.Leaderboards/<MaxStrength|Rebirths|Income>` (BasePart; el tablero se pinta en su cara trasera, +Z local).
- **Datos en versión 7** (migración 6 -> 7: `ProcessedReceipts`, `Settings`, `MaxStrength`, `Daily`, `RedeemedCodes`, `Missions`). **Versión 8** añade `PlotMachineLevel`. **Versión 9** elimina `UnlockedMachines` y `CurrentMachine` (migración 8 -> 9; además `migrate` los borra siempre, así que los perfiles antiguos se limpian solos). **Versión 10** añade `SpeedMachineLevel` (migración 9 -> 10, a 0).

## Mapa en línea recta, parcelas y máquina personal (cambios recientes)

### Mapa en línea recta (`Config.World`, `Config.Plot`)

Todo el mapa es una recta a lo largo del eje X con un camino central de **40 studs** de ancho (|z| < 20, sin objetos que lo bloqueen: solo marcas planas sin colisión):

- **Base** (x = 0 .. 144): 4 parcelas de 60x60 (2 por lado, enfrentadas, celdas de 72 studs; `Config.World.BaseLength` = `PerSide` x `CellSize`), todas iguales, con la entrada (puerta de la valla, plaza, dos máquinas personales con sus placas) mirando al camino y una acera de 4 studs. Arco "BASE" al inicio, farolas en las aceras y tableros de clasificación en el extremo oeste (x = -14), mirando al camino.
- **Zonas** a continuación, en orden Playa, Selva, Volcán, Glaciar, Cielo, Espacio: tramos de 240 studs (`Config.getZoneX0(i)` = 144 + (i-1) x 240) con terreno y decoración a los lados, **arco de entrada** a lo ancho del camino, pad de teletransporte plano y la **arena circular del jefe** (radio 30, tangente al camino, al final del tramo; el lado alterna: Playa -Z, Selva +Z, ...). El jefe queda en el centro de su arena (`BossSpawn`); la mitad del camino del lado contrario (z < ~11 hacia el otro lado) queda fuera del alcance de aggro, así que se puede pasar de largo.
- El teletransporte de zonas y "Mi parcela" siguen funcionando. La ambientación (`Ambience`) usa `Config.getZoneIndexAtX(x)` (antes de la Playa cuenta como Playa).

### Aparecer en la parcela: causa raíz y solución

Causa: la aparición dependía de un único teletransporte "de una vez" y de varias carreras. (1) La parcela solo se asignaba tras cargar los datos (DataStore, hasta varios segundos) cuando el personaje ya había aparecido en el SpawnLocation global; (2) el teletransporte era un solo `task.defer` que se ejecutaba tras `refresh()` (si algo fallaba al construir la parcela/placa, nunca llegaba) y que podía adelantarse a la colocación final del personaje por el motor; (3) si no había personaje/HumanoidRootPart o el Humanoid aún no tenía vida en ese instante, `spawnAtPlot` no hacía nada y no había reintento; (4) el SpawnLocation global (Spawn) seguía siendo el de mayor prioridad en cada reaparición.

Solución (`PlotService`): la parcela se asigna en `PlayerAdded` (sin esperar a los datos); cada parcela tiene un `SpawnLocation` propio (Neutral, `Duration = 0`, invisible, junto a la entrada) que solo está activo con dueño, y se pone en `player.RespawnLocation`; los SpawnLocation globales quedan desactivados (el de respaldo `FallbackSpawn` solo se activa si no hay parcela libre); en cada `CharacterAdded` (y al asignar, si el personaje ya existe) se espera `HumanoidRootPart` y se hace `PivotTo` al punto de la parcela, comprobando 4 veces (0, 0.1, 0.25 y 0.5 s) por si el motor recoloca al personaje. Nota: no se pudo ejecutar Roblox aquí; el diagnóstico sale del análisis del código.

### Máquina personal (la única máquina)

- Las máquinas de entrenamiento de las zonas (modelos, ProximityPrompts, compra, `Config.Zones[].Machines`, `UnlockedMachines`/`CurrentMachine`, textos de `ZonePanel`) se eliminaron por completo. La migración de datos 8 -> 9 borra los campos antiguos.
- A la derecha de la entrada de cada parcela (lado del camino) hay un banco de pesas con discos y, a su lado, una placa de presión neón (anillo y título naranjas) con cartel ("Mejorar máquina de fuerza", nivel, bonus actual > siguiente, coste; verde si puedes pagarlo, rojo si no). Pisarla (solo el dueño, debounce 1 s en servidor) sube un nivel; la máquina cambia de aspecto cada 20 niveles (Hierro, Bronce, Plata, Oro con brillo, Titán neón).
- **Fórmulas** (`Config.PlotMachine`): coste del nivel n -> n+1 = `floor(100 x 1.45^n)`; multiplicador = `1.25^n`; máximo nivel 100. Se aplica **siempre**, en cualquier parte del mapa: fuerza por entrenamiento = rebirth (`1 + 0.5 x rebirths`) x máquina personal x boosts (`TrainingService.getStrengthMultiplier`). El rebirth reinicia el nivel a 0.
- **Máquina de velocidad** (cinta de correr, a la izquierda de la entrada, con su placa de mejora cian; mismo estilo de placa y cartel). `Config.SpeedMachine`: coste del nivel n -> n+1 = `floor(50 x 1.4^n)` (más barata que la de fuerza: 100 x 1.45^n), `WalkSpeed = 16 + 2 x nivel`, nivel máximo 30 (= 76), el aspecto cambia cada 10 niveles (Básica, Turbo, Pro, Rayo). Coste acumulado: nivel 5 = 546, 10 = 3.5K, 20 = 104K, 30 (máximo) = 3.0M (la de fuerza llega a 15.4M en el nivel 30). `SpeedService` aplica `Humanoid.WalkSpeed` en el servidor en cada `CharacterAdded`, al cargar los datos, al mejorar y al hacer rebirth (vuelve a 16, igual que la de fuerza se reinicia). El HUD muestra la velocidad en un chip 👟 sobre los chips de boosts (remote `SpeedChanged`); `RebirthPanel` indica que el nivel de las dos máquinas se reinicia.
- **Código compartido:** `PlotUpgradePad` (placa, cartel, cobro, validación, debounce, animación, reconstrucción por nivel/tamaño) es la lógica común; `PlotMachines` define cada máquina (modelo, textos, coste, efecto, `onUpgraded`). Añadir otra máquina = una definición nueva en `PlotMachines.lua` + su campo de datos.

### Economía de la máquina personal

Supuestos: 6 objetos colocados con valor medio 8 x `MoneyBase` de la zona (la media teórica por drop es ~29 x, la mediana ~1-5 x), 10 min de farmeo, entrenar a 4 clics/s (el máximo del servidor es ~6.7/s), sin rebirth ni boosts. "Min. para llegar a su fuerza" = tiempo entrenando desde fuerza 0 con ese nivel puesto (en la práctica se va entrenando mientras se sube).

| Zona | Fuerza rec. jefe | Dinero/s | Monedas en 10 min | Nivel con 10 min | Mult. | Siguiente jefe: nivel necesario | Coste acumulado | Min. de ingresos | Min. para llegar a su fuerza |
|---|---|---|---|---|---|---|---|---|---|
| Playa | 300 | 48 | 28.8K | 13 | x18.2 | 0 (x1) | 0 | 0 | 10.4 |
| Selva | 2.5K | 480 | 288K | 19 | x69.4 | 8 (x5.96) | 4.12K | 0.1 | 14.0 |
| Volcán | 20K | 4.8K | 2.88M | 25 | x265 | 18 (x55.5) | 178K | 0.6 | 12.0 |
| Glaciar | 160K | 48K | 28.8M | 31 | x1.01K | 27 (x414) | 5.05M | 1.8 | 13.1 |
| Cielo | 1.3M | 480K | 288M | 37 | x3.85K | 36 (x3.08K) | 143M | 5.0 | 13.5 |
| Espacio | 10M | 4.8M | 2.88B | 44 | x18.4K | - | - | - | - |

Lectura: con el dinero de cada zona se compran los niveles necesarios para llegar a la fuerza recomendada del jefe siguiente en 15 min de entrenamiento o menos, y el coste de esos niveles son entre segundos y ~5 min de ingresos (el cuello de botella es entrenar, no el dinero). Curva de niveles: 1: 100 (x1.25), 5: 1.2K acum. (x3.05), 10: 8.9K (x9.3), 20: 375K (x86.7), 30: 15.4M (x808), 50: 26B (x70K), 100: 3e18 (x4.9e9). Un x8 de fuerza (siguiente jefe) cuesta ~9.3 niveles = ~x24 de coste, por debajo del x10 de ingresos por zona más lo acumulado de zonas anteriores.

- **Parcela:** suelo SmoothPlastic de un color pastel propio por parcela (rosa, celeste, amarillo, lila; más claro si está libre), borde blanco, valla cartoon con puerta y pilares con remate neón, plaza de entrada crema y cartel de dueño grande (tablón en las dos caras + nombre visible de lejos).
- **Máquinas siempre visibles:** las dos máquinas y sus placas se construyen al iniciar el servidor en TODAS las parcelas (con o sin dueño, nivel 0); el dueño solo cambia el texto/estado de la placa ("Parcela libre", "Cargando...", coste verde/rojo) y el nivel. Al liberar una parcela vuelve a nivel 0 sin borrar nada. Cada pad se construye en `pcall` (placa y máquina por separado) con `warn` claro si falla, así un error no rompe el resto. Causa del bug anterior: se creaban solo en `refresh()`, tras cargar los datos de un dueño (en Studio sin API, `DataService` reintenta ~31 s antes de usar el perfil temporal), se borraban al liberar la parcela y cualquier error abortaba la construcción de todo lo demás.
- **Cámara** (`src/client/CameraGuard.lua`): las cinemáticas piden la cámara con `acquire/release`; al terminar siempre se restaura `CameraType = Custom`, `CameraSubject = Humanoid`, FOV y controles. Un vigilante corrige cualquier estado colgado cada 0,5 s. El entrenamiento por clic usa `UserInputService.InputBegan/Ended` (sin `ContextActionService` ni Sink) y solo cuenta un clic izquierdo/tap corto sin arrastre.
- **Gráficos (estilo cartoon):** `default.project.json` fija `Lighting` luminoso (`Technology = ShadowMap`, `Brightness = 3`, `Ambient`/`OutdoorAmbient` claros, `ExposureCompensation = 0.3`), un `ColorCorrection` (`AT_Ambience_CC`: Saturation +0.15, Contrast +0.08), `Atmosphere` ligera y `Sky` de cielo azul, además de las opciones de cámara de `StarterPlayer`. La decoración es cartoon (árboles de tronco marrón cálido y copa de bolas verdes, flores de colores, rocas redondeadas gris claro) y todo es SmoothPlastic.

## Aspecto visual

**Estilo caricaturesco brillante (cartoon).** Nada de texturas realistas: el suelo, caminos, decoración, parcelas y máquinas son Parts de `SmoothPlastic` (o `Neon`/`Glass` para brillos y agua) con colores vivos. `WorldProps` convierte automáticamente cualquier material con textura (Slate, Grass, WoodPlanks, Marble, Metal...) en `SmoothPlastic` y aclara/satura un poco los colores. `Lighting.Technology = ShadowMap` ya viene en `default.project.json` (si abres un lugar propio, ponlo en Explorer > Lighting > Propiedades; los scripts no pueden cambiarlo).

**Mapa cartoon** (`WorldBuilder`, `WorldProps`, `BossModels` en `src/server/Services/`; solo se genera si no existe `Workspace.Zones`):
- **Suelo (Parts SmoothPlastic, carpeta `Workspace.Suelo`):** la Base es pasto verde brillante (108,214,82) con camino gris claro, aceras crema, bordillos de colores alternos (rosa, amarillo, celeste, lila), farolas, árboles, setos y flores. Zonas: Playa de arena amarilla con agua turquesa `Glass` transparente (poco profunda), Selva verde intenso, Volcán rojo/naranja con ríos y cimas de lava `Neon` (volcanes de discos a rayas), Glaciar celeste/blanco con lagos, Cielo lila/rosa pastel con nubes blancas y Espacio morado/azul profundo con estrellas y cristales de neón. Las manchas de color del suelo se apilan con alturas distintas (0.02-0.09) para evitar z-fighting.
- **Cordillera** (`WorldBuilder.buildBoundary`, semilla `Config.World.Seed + 777`): todo el mapa (Base y zonas) queda rodeado a ambos lados y en los dos extremos por montañas de Terrain liso recoloreado (`SetMaterialColor`) en tres filas: picos altos al fondo (r 100-135, a veces con segunda cumbre y cima blanca redondeada), fila media (r 55-80) con rocas claras asomando y colinas bajas delanteras (r 14-26) con árboles cartoon (`Props.jungleTree`/`palm`/`pine`/`obsidian`) y rocas, en `Workspace.Zones/MontanasDecor` (sin colisión). Franjas de color: falda de pasto brillante, ladera más oscura o del tono de la zona, roca clara y cima blanca; verdes en la Base y la Selva, arena con pie verde en la Playa, rojo/naranja con cima amarilla, lava Neon y humo en el Volcán, celeste en el Glaciar, rosa/lila en el Cielo y morado/azul con cristales Neon en el Espacio. En la Base hay 2 cascadas (Parts Neon finos por la ladera + charca circular con espuma de partículas) en x = 45 (lado -Z) y x = 100 (lado +Z). Nada delantero pasa de |z| = 92 (parcelas |z| <= 84, camino |z| < 20). Además hay 4 paredes invisibles (`Workspace.Zones/Limites`: Transparency 1, CanCollide true, 600 studs de alto, en |z| = 96, x = -36 y x = fin) para que nadie salga del mapa. Nota: en Cielo y Espacio el suelo flotante llega a |z| = 84, así que las montañas de esos tramos rodean un vacío de ~16 studs.
- Decoración procedural con semilla fija (`Config.World.Seed`, `Random.new`): el mapa es idéntico en cada servidor. Todo está anclado, la decoración pequeña no proyecta sombra y el follaje no tiene colisión.
- Camino recto (color pastel por zona, bordillo blanco con línea de neón suave y línea central), transiciones con manchas mezcladas en cada frontera (fuera del camino), arco de entrada con cartel `SurfaceGui` (FredokaOne con trazo), pad de inicio plano blanco con anillo de neón y arena circular del jefe con borde blanco.
- Jefes (`BossModels`): modelo grande de ~35 partes soldadas con ojos de neón, cuernos, dientes y adornos por zona (corona, pelaje, grietas de lava, púas de hielo, alas y halo, esferas orbitales). `src/client/BossAnimator.lua` los anima solo en el cliente (respiración/flotación, balanceo de brazos, cabeza, alas, halo y órbitas); solo se animan los cercanos a la cámara.
- Parcelas: suelo pastel propio, borde blanco y postes que siguen al tamaño, pedestales blancos SmoothPlastic teñidos por rareza con aro de Neon desde Épico. Máquinas y placas cartoon: base de colores vivos, bordes Neon suaves con el color de la etapa, placa blanca con anillo neón y carteles grandes (placa 340x160, máquina 320x105).
- Un mapa propio (`Workspace.Zones`, `Workspace.Plots`) sigue funcionando con los mismos contratos y no se toca.

**Ambientación por zona** (`src/client/Ambience.lua`): según la X del jugador se hace tween de `Lighting` (ClockTime, Ambient, OutdoorAmbient, niebla), `Atmosphere`, `ColorCorrection`, `Bloom`, `SunRays` y `Sky`. La **Base** (x < `BaseLength`, donde se aparece) tiene su propio perfil de día alegre (ClockTime 14, Brightness 3, niebla lejana); las zonas de jefes tienen perfiles igualmente luminosos y saturados con su tono (verde en la Selva, anaranjado en el Volcán, celeste en el Glaciar, lila en el Cielo, morado con estrellas en el Espacio). Hay partículas ambientales alrededor del jugador en las zonas (brisa en la Playa, hojas en la Selva, ceniza/brasas en el Volcán, nieve en el Glaciar, volutas en el Cielo, estrellas en el Espacio). Los efectos se llaman `AT_Ambience_*` y no chocan con las cinemáticas. Música/ambiente: `Config.Sounds.AmbiencePlaya/Selva/Volcan/Glaciar/Cielo/Espacio` están en `0` (TODO); con un id distinto de 0 se reproducen en bucle con crossfade al cambiar de zona.

**UI estilo simulador** (`src/client/UI/Theme.lua`, `SideBar.lua`, `PanelKit.lua`, `HUD.lua`):
- Fuente `FredokaOne` y trazos negros gruesos en todo; botones de esquinas 0.25 con degradado de dos tonos, trazo oscuro, sombra y animación hover (1.08) / click (0.92) con sonido `Config.Sounds.Click` (0 = silencio).
- Columna izquierda de botones cuadrados con icono emoji y etiqueta (🛒 Tienda, 🎁 Premios, 🎒 Inventario, 🌍 Zonas, ♻️ Rebirth, 🤝 Intercambio, 🏠 Parcela) y globo rojo con número en la esquina (Premios: recompensas por cobrar). En pantallas bajas usa dos columnas y se reduce.
- Píldoras de Fuerza 💪 y Monedas 💰 arriba al centro con conteo animado y "pop" al cambiar, dinero/s debajo; chips de boosts con icono y mm:ss arriba a la derecha; botón ENTRENAR verde grande abajo al centro y ATACAR rojo a su lado (apilado encima en pantallas estrechas para no tapar los controles táctiles de la esquina inferior derecha).
- Ventanas (`PanelKit.decorate`/`createPanel`): barra de título de color, botón X rojo redondo, fondo con degradado, `UIScale` según `ViewportSize` (móvil), animación de apertura (escala desde 0.8 + fade) y cierre automático de las demás ventanas. Tarjetas de objetos con borde brillante del color de rareza y nombre con degradado de rareza. Toasts y confirmaciones con el mismo estilo.
- Los paneles antiguos se restilizan automáticamente (`Theme.autoStyle`): fuente, trazo, esquinas y hover.

## TODO del usuario (pasos manuales)

1. **Sonidos:** subir los mp3 de `assets/sounds/` a Creator Hub y pegar los ids en `Config.Sounds` (ver sección "Sonidos").
2. **Developer Products:** crear 6 productos en Creator Hub (Monetization > Developer Products) con los precios de `Config.Products` y pegar cada id en su `Id`.
3. **Game Passes:** crear 4 pases (Auto-entrenar, x2 Dinero, +4 Espacios, Suerte+), ponerles precio y pegar los ids en `Config.Passes`.
4. **Máximo de jugadores = 4:** Game Settings > Lugares (Places) > Máximo de jugadores (Maximum Players) debe ponerse en **4**; no se puede fijar por código. Hay 4 parcelas (`Config.Plot.Count`): con más jugadores, los extra no tendrían parcela.
5. **Activar API services** (Game Settings > Security > Enable Studio Access to API Services) para probar DataStore, OrderedDataStore y compras en Studio.
6. Studio: `Lighting > Technology = ShadowMap` ya lo fija el proyecto de Rojo (ver "Aspecto visual"). Opcional: ids de `Config.Sounds.Ambience<Zona>` y `Click`.
7. Opcional: cambiar/añadir códigos en `Config.Retention.Codes` y ajustar el balance de recompensas.

## Cómo publicar

1. `rojo serve` y conecta el plugin en Studio (o `rojo build -o AscensoTitan.rbxlx` y abre el archivo).
2. Rellena los ids (sonidos, productos, pases) y activa API services.
3. File > Publish to Roblox (primera vez: crea el lugar/experiencia). Los productos y pases deben pertenecer a la misma experiencia.
4. En Creator Hub: pon MaxPlayers = 8, revisa los pases/productos (activos y con precio) y las restricciones de edad/privacidad.
5. Prueba en un servidor real con dos cuentas: compras (con el saldo de prueba o un precio mínimo), guardado al salir, intercambios y clasificaciones (tardan hasta 3 min en aparecer).
6. Pon la experiencia en pública (Game Settings > Permissions).

## Sonidos

`Config.Sounds` tiene una clave por sonido y todos los ids están en `0`: con id 0 el juego no reproduce nada. Claves: `LootEpic`, `LootLegendary`, `LootMythic`, `LootSecret`, `SecretAnnouncement`, `BossHit`, `BossDefeated`, `Train`, `Purchase`, `Rebirth`, `Click` y `Ambience<Zona>` (Playa, Selva, Volcan, Glaciar, Cielo, Espacio; en bucle con crossfade).

Cómo activar un sonido:

1. Coloca el mp3 en `assets/sounds/` (nombres sugeridos en los comentarios de `Config.Sounds`, p.ej. `loot_epic.mp3`).
2. Súbelo en Creator Hub > Assets > Audio (o Studio > Asset Manager > Audio > Import). Espera a que sea aprobado.
3. Copia el Asset ID numérico y pégalo en la clave correspondiente de `Config.Sounds`.

## Roadmap

- **Fase 3 (hecha):** jefes, botín por rareza, ingresos por objetos colocados, inventario y cinemáticas (desde Épico).
- **Fase 4 (hecha):** parcela visual, venta de objetos y rebirth (+2 espacios por rebirth).
- **Fase 5 (hecha):** intercambios entre jugadores (requiere rebirth >= 1).
- **Fase 6 (hecha):** tienda de pociones x2 Fuerza y x2 Suerte (15/30/60 min; el tiempo se pausa al salir) y pases.
- **Fase 7 (hecha):** recompensa diaria, tiempo jugado, códigos, misiones diarias y clasificaciones globales.
