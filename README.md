<h1 align="center">AI Frontier Status</h1>

<p align="center">
  <strong>A lightning bolt on your Omarchy bar that watches official AI status pages.</strong><br>
  It goes red when something you enabled is having a bad day.
</p>

<p align="center">
  <a href="https://x.com/OllieEdgeley"><img src="https://img.shields.io/badge/Follow_on_X-000000?style=for-the-badge&amp;logo=x&amp;logoColor=white" alt="Follow on X"></a>
  <a href="https://buymeacoffee.com/ollieedgeley"><img src="https://img.shields.io/badge/Buy_me_a_coffee-5F7FFF?style=for-the-badge&amp;logo=buymeacoffee&amp;logoColor=white" alt="Buy me a coffee"></a>
  <a href="https://www.paypal.biz/ollieedgeley"><img src="https://img.shields.io/badge/PayPal-003087?style=for-the-badge&amp;logo=paypal&amp;logoColor=white" alt="Support via PayPal"></a>
</p>

<p align="center">
  <a href="#-install">Install</a> &nbsp;·&nbsp;
  <a href="#-pick-your-roster">70 companies</a> &nbsp;·&nbsp;
  <a href="#%EF%B8%8F-controls">Controls</a>
</p>

<p align="center">
  <img src="preview.png" alt="Frontier Status panel with Anthropic, DeepSeek, Google, OpenAI, and xAI all operational">
</p>

## ⚡ What it does

- 📡 Polls only the companies you turn on
- 🔴 Turns the bar icon red when one of them degrades
- 🌐 Shows “Connecting…” and retries initial failed checks for up to 30 seconds while networking starts; confirmed outages still turn red immediately
- 🖱️ Click a row to open that vendor's own status page
- ⏱️ One interval for everyone, 30 seconds to an hour

Every company starts off. Open settings and pick your roster. Official feeds only, no crowd-sourced "is it down" noise.

## 🚀 Install

```sh
omarchy plugin add https://github.com/ollieedgeley/ai-frontier-status.git --enable
```

## 🕹️ Controls

- ⚙️ Gear or `s` for settings
- 🔄 `r` to refresh
- ⎋ Esc to close

<table>
  <tr>
    <th>Main panel</th>
    <th>Settings</th>
  </tr>
  <tr>
    <td width="50%" valign="top"><img src="docs/images/status-panel.png" alt="Frontier Status panel showing Anthropic, OpenAI, and xAI operational"></td>
    <td width="50%" valign="top"><img src="docs/images/settings-panel.png" alt="Settings panel with poll interval, company filter, and individual company toggles"></td>
  </tr>
</table>

## 🏢 Pick your roster

70 companies, all off until you pick them.

AI21 · Anthropic · AssemblyAI · Baseten · Black Forest Labs · Bolt · Browserbase · Cartesia · Cerebras · Cloudflare Workers AI · Cohere · Cursor · Deepgram · DeepInfra · DeepSeek · Descript · Devin · ElevenLabs · Exa · Fal · Firecrawl · Fireworks · GitHub Copilot · Google · Grammarly · Groq · HeyGen · Hugging Face · Hume · Ideogram · Jina · Lambda · LangSmith · Lovable · Luma · Midjourney · MiniMax · Mistral · Modal · Moonshot · Nebius · Novita · Nscale · OpenAI · OpenRouter · Otter · Perplexity · Pinecone · Poe · Qdrant · Recraft · Replicate · Replit · Runway · SambaNova · Scale AI · Sourcegraph · Stability AI · Suno · Synthesia · Tabnine · Tavily · Together · TypeSafe · Vercel · Warp · Weights & Biases · Windsurf · xAI · Zed

## 🗑️ Remove

```sh
omarchy plugin remove io.github.ollieedgeley.ai-frontier-status
```

## ⚖️ License

[MIT](LICENSE) © 2026 Ollie Edgeley
