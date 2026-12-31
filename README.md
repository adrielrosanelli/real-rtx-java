# Real RTX Java

<p align="center">
  <img src="./icon.png" alt="Real RTX Java Icon" width="160" />
</p>

Shader pack de **Ray Tracing / Path Tracing em tempo real** para **Minecraft Java Edition (Iris Shaders)**, desenvolvido para entregar iluminação global realista, reflexos 3D, água física com cáusticas, iluminação subaquática, vidro contínuo sem divisórias e alto desempenho.

---

## Galeria (In-Game)

| Reflexos 3D no Lago | Horizonte e Nuvens Volumétricas |
| :---: | :---: |
| ![Lake Reflections](./screenshots/01_lake_reflections.png) | ![Horizon and Clouds](./screenshots/02_horizon_clouds.png) |

| Refração e Cáusticas na Água | Vista Subaquática |
| :---: | :---: |
| ![Water Caustics](./screenshots/03_water_caustics.png) | ![Underwater View](./screenshots/04_underwater_view.png) |

| Iluminação Subaquática (Glowstone) |
| :---: |
| ![Underwater Glowstone](./screenshots/05_underwater_glowstone.png) |

---

## Principais Recursos

- **Iluminação Global Ray-Traced (GI):** combina *Reflective Shadow Map (RSM)* 3D com *Screen-Space Ray-Traced GI*, reprojeção temporal e denoiser bilateral (preservando bordas nítidas sem ruído).
- **Sombras Suaves PCSS + Sombras Coloridas:** penumbra variável realista e transmissão de cor através de vidros tingidos.
- **Água Física + Iluminação Subaquática:** ondas animadas, refração, absorção de profundidade Beer-Lambert, reflexos 3D Ray-Marched, cáusticas animadas e raios de sol volumétricos (godrays) tanto fora quanto debaixo d'água.
- **Vidro Sem Divisórias:** vidro transparente, colorido, escurecido e painéis renderizados de forma contínua, com reflexo Fresnel 3D e sem efeito "X-Ray" sobre a água.
- **Reflexos 3D em Metais e Chuva:** reflexos reais em blocos metálicos/polidos (ouro, ferro, diamante, cobre, ametista, etc.) e poças reflexivas dinâmicas durante a chuva.
- **Atmosfera Física e Noite Realista:** espalhamento atmosférico Rayleigh/Mie, nuvens volumétricas, estrelas cintilantes, noites e cavernas escuras de verdade, luz dinâmica de tocha na mão/offhand e Bloom HDR.
- **Compatibilidade Total:** funciona com Sodium, Iris, mobs, itens, mão e mods de blocos/biomas (e em servidores multiplayer sem precisar instalar nada no servidor).

---

## Requisitos

- **Minecraft Java Edition** `1.21.x` (testado na `1.21.10`)
- **Iris Shaders** `1.9+` (recomendado junto com **Sodium**)
- GPU compatível com OpenGL 3.3+ (otimizado para **RTX 3060+**)

---

## Instalação

1. Baixe o arquivo **`RealRTXJava-v1.0.0.zip`** na aba [Releases](https://github.com/adrielrosanelli/real-rtx-java/releases).
2. Copie o `.zip` para a pasta `shaderpacks` da sua instância do Minecraft (não precisa extrair).
3. No jogo, abra **Opções → Gráficos → Pacotes de Shaders** (ou aperte `O`), selecione **`RealRTXJava-v1.0.0.zip`** e clique em **Aplicar**.

---

## Configurações no Jogo (Menu do Iris)

Dentro de **Configurações do Shader Pack** você pode ajustar em tempo real:

- **Qualidade Ray-Traced GI** (`Baixa` / `Média` / `Alta`)
- **Reflexos Ray-Traced**
- **Raios Volumétricos (Godrays)**
- **Nuvens Volumétricas**
- **Ondas Animadas na Água**
- **Bloom HDR**
- **Poças Reflexivas na Chuva**
- **Vento nas Folhas e Grama**
- **Suavidade das Sombras (PCSS)**
- **Exposição**, **Intensidade do GI** e **Saturação das Cores**

## Licença

Distribuído sob a licença [MIT](./LICENSE).
