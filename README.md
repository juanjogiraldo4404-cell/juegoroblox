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

- **Zonas** (Config.Zones): Playa, Selva (1K), Volcán (50K), Glaciar (1M), Cielo (50M) y Espacio (1B + 1 rebirth), alineadas en el eje X. `ZoneService` genera el mapa si no existe `Workspace.Zones` (cartel, barrera de neón, máquinas con ProximityPrompt).
- **Acceso validado en servidor:** al tocar una zona sin cumplir el requisito se devuelve al jugador a la zona anterior con aviso; al cumplirlo por primera vez se desbloquea y se notifica.
- **Máquinas:** multiplican la fuerza por entrenamiento; compra (monedas + fuerza) y uso validados en servidor, con comprobación de distancia.
- **Teletransporte** a zonas desbloqueadas desde el botón "Zonas" del HUD; notificaciones tipo toast.
- **Boosts que se pausan al salir:** `data.Boosts[nombre]` guarda segundos restantes; `BoostService` descuenta solo con el jugador conectado. El HUD muestra el contador mm:ss.
- Datos en versión 3 (migraciones: boosts a segundos restantes, zonas/máquinas).

## Fase 3 (implementada) - Jefes, botín y cinemáticas

Cambios de diseño respecto a la Fase 2:
- **Zonas libres:** no hay muros ni validación por `Touched`. Se puede caminar por todo el mapa; el reto es que cada jefe es mucho más fuerte. Una zona se **descubre** al derrotar al jefe de la anterior (Playa siempre) y el panel Zonas permite teletransportarse solo a zonas descubiertas. `RecommendedStrength` es solo informativa.
- **Entrenar da solo Fuerza.** Las monedas salen únicamente de los objetos colocados en la parcela.
- **3 máquinas por zona**, compradas con monedas (se valida dinero y distancia; ya no hay fuerza mínima). Playa_1 es gratis.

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
- Precio de máquinas = `MoneyBase` x 1000 / 3000 / 9000 (Playa: gratis, 1K, 3K). Con un objeto Común/Raro/Épico por muerte de jefe (cada 1-3 min), en unos 10-15 minutos en la zona se compran 2-3 máquinas con el dinero de esa zona (la suerte con Legendario/Mítico lo acelera mucho; los objetos de zonas anteriores siguen sumando).
- Los multiplicadores de máquina suben x2 por máquina (1 a 131072), igual que la vida de los jefes sube x8 por zona.

## Fase 4 (implementada) - Parcela visual y Rebirth

- **Parcelas** (`PlotService`): 8 parcelas en una zona "Base" pegada a la Playa (junto al spawn), generadas por código si no existe `Workspace.Plots`. Se asigna una libre al entrar (con cartel "Parcela de <nombre>") y se libera al salir (el servidor admite 8 jugadores; con más, los extra no tienen parcela). Un mapa propio puede usar `Workspace.Plots/<modelo>` con una BasePart `Floor` (frente = +Z local).
- **Pedestales** = espacios (6 + 2 por rebirth). Cada objeto colocado aparece sobre su pedestal como un modelo simple (forma, material y color por rareza en `Config.PlotVisuals`), con cartel de nombre y "$X/s"; Épico o superior añade partículas y PointLight. Colocar/quitar en el Inventario actualiza los pedestales; cada objeto conserva su pedestal mientras siga colocado.
- **Crecimiento:** cada 5 rebirths el lado de la parcela crece 5 studs (máximo 48, el tamaño de la celda).
- **Mi parcela:** botón en el panel Zonas que teletransporta a tu parcela.
- **Vender:** en el Almacén, botón "Vender $X" (dinero/s x 60) con confirmación. Solo objetos no colocados; validado en servidor.
- **Rebirth** (`RebirthService`, panel "Rebirth"): el rebirth n requiere monedas >= 10K x 2.5^n, fuerza >= 2.5K x 4^n y haber derrotado al jefe de la zona de índice min(n+1, 6) (`data.BossesDefeated`). Reinicia Fuerza, Monedas y máquinas (vuelve a Playa_1); mantiene objetos, inventario, zonas descubiertas y mascotas; suma +1 Rebirths (multiplicador de fuerza permanente 1 + 0.5 x n) y +2 espacios. Todo se valida en el servidor; el cliente muestra los requisitos con check/cruz, la recompensa y una confirmación, y reproduce una cinemática corta con el sonido Rebirth.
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
- **Códigos** (`CodeService`, Remote `RedeemCode`): `Config.Retention.Codes = { CODIGO = { Reward, Expires? } }`. Una vez por jugador (`data.RedeemedCodes`), sin distinguir mayúsculas, con cooldown. Incluidos: `LANZAMIENTO` (Poción x2 Suerte 10 min) y `TITAN` (monedas = MoneyBase x 1000, el coste de una máquina de tu zona).
- **Misiones diarias** (`MissionService`): 3 distintas al azar del pool `Config.Retention.Missions` (entrenar N veces, derrotar N jefes, conseguir un Épico+, colocar objetos), con progreso y recompensa; se renuevan cada día UTC. El progreso llega por el bus `Events.lua`.
- **Panel "Recompensas"** (botón arriba a la derecha, con aviso "(!)" si hay algo que cobrar): pestañas Diaria, Tiempo, Misiones y Códigos.
- **Clasificaciones globales** (`LeaderboardService`, OrderedDataStore): Fuerza máxima total (`data.MaxStrength`, no se pierde al hacer rebirth), Rebirths y Dinero/s. Se escribe y se lee cada 180 s (`Config.Leaderboards.UpdateInterval`). Tableros físicos con `SurfaceGui` (top 10) generados en la Playa; para usar los tuyos crea `Workspace.Leaderboards/<MaxStrength|Rebirths|Income>` (BasePart; el tablero se pinta en su cara trasera, +Z local).
- **Datos en versión 7** (migración 6 -> 7: `ProcessedReceipts`, `Settings`, `MaxStrength`, `Daily`, `RedeemedCodes`, `Missions`). **Versión 8** añade `PlotMachineLevel` (ver Máquina personal).

## Máquina personal de la parcela, cámara y combate (cambios recientes)

- **Aparecer en la parcela:** al cargar los datos y en cada reaparición (también tras morir) el jugador aparece en la entrada de su parcela (`PlotService`). Sin parcela libre (servidor lleno) recibe un aviso y no pasa nada más.
- **Máquina personal:** a la derecha de la entrada hay un banco de pesas con discos y, a su lado, una placa de presión neón con cartel ("Mejorar máquina", nivel, bonus actual > siguiente, coste; verde si puedes pagarlo, rojo si no). Pisarla (solo el dueño, debounce 1 s en servidor) sube un nivel: la placa se hunde, suena `Purchase` (sonido integrado si el id es 0), salen partículas y la máquina cambia de aspecto cada 5 niveles (Hierro, Bronce, Plata, Oro con brillo, Titán neón).
- **Fórmulas** (`Config.PlotMachine`): coste = `floor(100 x 1.6^nivel)`; multiplicador = `1 + nivel x 0.5`; máximo nivel 20 (x11). Coste acumulado: nivel 5 ~1,6 K (x3,5), nivel 10 ~18 K (x6), nivel 20 ~2 M (x11). Referencia: la máquina Playa x2 cuesta 1.000 y el primer rebirth 10.000 monedas.
- **Cómo se usa:** no hay que "equiparla": su multiplicador se aplica a **cada entrenamiento mientras estás dentro de tu parcela** (el servidor comprueba la posición) y se multiplica con rebirth, máquina de zona y boosts (`TrainingService.getPlotMachineMultiplier`). Así entrenar en casa compensa frente a quedarse en la zona.
- **Rebirth:** SÍ reinicia el nivel a 0 (junto a Fuerza, Monedas y máquinas de zona), para que cada rebirth vuelva a exigir la inversión.
- **Parcela:** suelo de césped, valla de madera con puerta y pilares con remate neón, plaza de entrada de adoquín y cartel de dueño grande (tablón en las dos caras + nombre visible de lejos).
- **Cámara** (`src/client/CameraGuard.lua`): las cinemáticas piden la cámara con `acquire/release`; al terminar siempre se restaura `CameraType = Custom`, `CameraSubject = Humanoid`, FOV y controles. Un vigilante corrige cualquier estado colgado cada 0,5 s. El entrenamiento por clic usa `UserInputService.InputBegan/Ended` (sin `ContextActionService` ni Sink) y solo cuenta un clic izquierdo/tap corto sin arrastre.
- **Gráficos:** `default.project.json` fija `Lighting.Technology = Future`, `Brightness`, `EnvironmentDiffuseScale/SpecularScale = 1`, `GlobalShadows`, `ShadowSoftness`, y `Workspace.Terrain` (`Decoration`, olas y reflejos del agua) además de las opciones de cámara de `StarterPlayer`. La decoración se coloca con raycast al terreno (nada flota ni queda bajo el agua), con más variedad (palmeras, arbustos, rocas de varias piezas con cuñas, hierba, troncos, guijarros) y colores menos saturados.

## Aspecto visual

**`Lighting.Technology = Future` ya viene configurado en `default.project.json`** (si abres un lugar propio, ponlo en Explorer > Lighting > Propiedades). Es una propiedad que los scripts no pueden cambiar y es la que da las sombras, reflejos y la atmósfera que usa `Ambience`. Con `ShadowMap` o `Voxel` el juego funciona pero se ve más plano. En móviles de gama baja Roblox degrada solo la calidad.

**Mapa con Terrain** (`WorldBuilder`, `WorldProps`, `BossModels` en `src/server/Services/`; solo se genera si no existe `Workspace.Zones`):
- Cada zona usa `Workspace.Terrain` (FillBlock/FillBall/FillCylinder) con su material y relieve: Playa (Sand + Water, palmeras, muelle, boyas), Selva (Grass/LeafyGrass, árboles con lianas, rocas, setas brillantes), Volcán (Basalt + CrackedLava, dos volcanes con humo y brasas, charcas de lava neón con Fire), Glaciar (Snow/Glacier/Ice, lagos helados, montañas nevadas, pinos con nieve, muñecos), Cielo (isla de Grass con base de roca, nubes SmoothPlastic/ForceField, islas flotantes, arcoíris) y Espacio (Asphalt/Slate, cristales neón, asteroides, estrellas y planetas).
- Decoración procedural con semilla fija (`Config.World.Seed`, `Random.new`): el mapa es idéntico en cada servidor. Todo está anclado, la decoración pequeña no proyecta sombra y el follaje no tiene colisión.
- Caminos (material por zona), transiciones con manchas mezcladas en cada frontera, arco de entrada con cartel `SurfaceGui` (FredokaOne con trazo) y pad de inicio de mármol con anillo de neón.
- Máquinas con modelo reconocible: banco con barra y discos, saco de boxeo y cinta de correr (material y color según la zona; los discos crecen y brillan en las zonas altas). La `BasePart` con el Id de la máquina es una zona de interacción invisible (contrato de `ZoneService` sin cambios).
- Jefes (`BossModels`): modelo grande de ~35 partes soldadas con ojos de neón, cuernos, dientes y adornos por zona (corona, pelaje, grietas de lava, púas de hielo, alas y halo, esferas orbitales). `src/client/BossAnimator.lua` los anima solo en el cliente (respiración/flotación, balanceo de brazos, cabeza, alas, halo y órbitas); solo se animan los cercanos a la cámara.
- Parcelas: suelo de mármol, bordes de neón y postes que siguen al tamaño, pedestales de Marble teñidos por rareza con aro de Neon desde Épico; la Base tiene césped, senderos, farolas y setos.
- Un mapa propio (`Workspace.Zones`, `Workspace.Plots`) sigue funcionando con los mismos contratos y no se toca.

**Ambientación por zona** (`src/client/Ambience.lua`): según la X del jugador se hace tween de `Lighting` (ClockTime, Ambient, OutdoorAmbient, niebla), `Atmosphere`, `ColorCorrection`, `Bloom`, `SunRays` y `Sky` (estrellas en el Espacio). Hay partículas ambientales alrededor del jugador (brisa en la Playa, hojas en la Selva, ceniza/brasas en el Volcán, nieve en el Glaciar, volutas en el Cielo, estrellas en el Espacio). Los efectos se llaman `AT_Ambience_*` y no chocan con las cinemáticas. Música/ambiente: `Config.Sounds.AmbiencePlaya/Selva/Volcan/Glaciar/Cielo/Espacio` están en `0` (TODO); con un id distinto de 0 se reproducen en bucle con crossfade al cambiar de zona.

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
4. **MaxPlayers = 8:** Game Settings > Basic Info (o Studio > Game Settings > Players > Maximum Players). Las 8 parcelas solo alcanzan para 8 jugadores.
5. **Activar API services** (Game Settings > Security > Enable Studio Access to API Services) para probar DataStore, OrderedDataStore y compras en Studio.
6. Studio: `Lighting > Technology = Future` ya lo fija el proyecto de Rojo (ver "Aspecto visual"). Opcional: ids de `Config.Sounds.Ambience<Zona>` y `Click`.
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
