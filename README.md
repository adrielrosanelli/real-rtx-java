# Real RTX Java (`AdrielRTX_PT`)

Shader pack de **Ray Tracing / Path Tracing em tempo real** para **Minecraft Java Edition (Iris Shaders)**, desenvolvido para entregar iluminação global realista, reflexos 3D, água física com cáusticas, vidro contínuo sem divisórias e alto desempenho em placas RTX/modernas.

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

1. Baixe o arquivo [`AdrielRTX_PT.zip`](./AdrielRTX_PT.zip) deste repositório.
2. Copie o arquivo para a pasta `shaderpacks` da sua instância do Minecraft (não precisa extrair).
3. No jogo, abra **Opções → Gráficos → Pacotes de Shaders** (ou aperte `O`), selecione **`AdrielRTX_PT.zip`** e clique em **Aplicar**.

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

---

## Estrutura do Repositório

```text
.
├── AdrielRTX_PT.zip      # Pacote pronto para usar na pasta shaderpacks do Iris
└── shaders/              # Código-fonte GLSL completo
    ├── shaders.properties
    ├── block.properties
    ├── lang/             # Traduções (pt_br / en_us)
    ├── lib/              # Bibliotecas GLSL (settings, common, sky, raytrace)
    ├── shadow.*          # Mapa de sombras + Reflective Shadow Map (RSM)
    ├── gbuffers_*        # Renderização de terreno, água, vidro, mobs, mão e clima
    ├── deferred*         # Iluminação direta, PCSS, GI Ray-Traced e denoiser temporal
    ├── composite*        # Reflexos 3D, água, vidro, godrays e bloom HDR
    └── final.*           # Nitidez CAS, tone mapping ACES e balanço de cores
```

## Licença

Distribuído sob a licença [MIT](./LICENSE).
