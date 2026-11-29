# The Great Box

The Great Box is a reader and search interface for large local ZIM archives. It provides archive listing, full-text search, article reading, Argos Translate integration, and an API-only local AI research service powered by Ollama.

The project is intended for two use cases:

- **Human reading:** select an archive, search its contents, open results, and translate selected passages.
- **Local AI data exploration:** call the research API so an Ollama model can search local ZIM files, read relevant articles, and prepare evidence-based answers with archive and article references.

Large ZIM archives and Argos Translate model packages are intentionally not included.

## Features

- List available `.zim` archives and open an archive's main page.
- Search the selected archive or search all available archives.
- Open articles from search results.
- Disable article hyperlinks in the viewer. Archive content is navigated through the archive list and search results only.
- Select article text and send it to Argos Translate.
- Choose source and target languages from the included language index.
- Discover models installed on the configured Ollama server and select one from the UI.
- Provide local AI archive research through the HTTP API. The web interface does not contain an AI chat or prompt panel.
- Use separate Flask blueprints for page, archive, translation, and research routes.

## Project structure

```text
the-great-box/
├── app.py
├── config.py
├── blueprints/
│   ├── archives.py
│   ├── pages.py
│   ├── research.py
│   └── translation.py
├── services/
│   ├── archive_service.py
│   ├── ollama_service.py
│   └── translation_service.py
├── templates/
│   └── index.html
├── static/
│   ├── script.js
│   └── style.css
├── translate/
│   ├── download.json
│   └── index.json
├── zim_files/
│   ├── download.json
│   └── stack-exchange.json
├── data/
├── download.sh
├── download.bat
├── requirements.txt
├── start.sh
└── start.bat
```

## Requirements

- Python 3.10 or newer.
- An operating system supported by the Python wheels for `libzim` and Argos Translate.
- ZIM archive files placed in the archive folder.
- Optional: [Ollama](https://ollama.com/) with at least one model downloaded.
- Optional: Argos Translate model package files for the language pairs you intend to use.

The application does not download ZIM archives or Argos model packages automatically on startup, though helper scripts (`download.sh` and `download.bat`) are provided for selective downloading.

## Quick start

### 1. Download data (ZIM archives & translation models)

Use the provided selective downloader scripts to fetch ZIM archives and Argos Translate language models into their respective directories (`zim_files/` and `translate/`).

#### Linux and macOS

Make the downloader script executable once and run it:

```bash
chmod +x download.sh
./download.sh
```

#### Windows

Double-click `download.bat` or run it from Command Prompt / PowerShell:

```bat
download.bat
```

Both scripts allow you to:
- Select specific language pairs from `translate/download.json` (saved directly into `translate/` without renaming).
- Select specific ZIM archives from `zim_files/download.json` (downloaded sequentially and renamed automatically upon completion into `zim_files/`).
- Download all or individual Stack Exchange archives via the single `stack-exchange` option (backed by `zim_files/stack-exchange.json`).

*(Note: Update `TRANSLATE_JSON_DIR`, `ZIM_JSON_DIR`, and `STACK_JSON_DIR` at the top of `download.sh` or `download.bat` to match the directories where your JSON manifest files reside.)*

### 2. Start the application

#### Windows

1. Ensure one or more `.zim` files are in `zim_files`.
2. Ensure any Argos model packages (`*.argosmodel`) you use are in `translate`.
3. Double-click `start.bat`.

#### Linux and macOS

1. Ensure one or more `.zim` files are in `zim_files`.
2. Ensure any Argos model packages (`*.argosmodel`) you use are in `translate`.
3. Make the startup script executable once:

   ```bash
   chmod +x start.sh
   ```

4. Run:

   ```bash
   ./start.sh
   ```

The startup scripts reuse an activated virtual environment, `.venv`, or `venv`. If a project virtual environment already exists, the script runs `python app.py` with that environment and does not run `pip install` again. If no project virtual environment exists, the script creates `.venv`, installs the requirements for the initial setup, and starts the application. Updating `requirements.txt` later does not trigger an automatic installation; install updated requirements manually when needed.

### Manual setup

```bash
python -m venv .venv
.venv/bin/python -m pip install -r requirements.txt
.venv/bin/python app.py
```

On Windows, use `.venv\Scripts\python.exe` in place of `.venv/bin/python`.

## Network access

By default, the application listens on `0.0.0.0:2015`, so it is not restricted to `127.0.0.1`.

- On the computer running the application, open `http://127.0.0.1:2015`.
- From another device on the same network, open `http://<server-ip>:2015`, replacing `<server-ip>` with the host computer's LAN IP address.
- Allow inbound TCP traffic on the selected port in the host firewall if other devices cannot connect.
- Set `PORT` to use a different port and `HOST` to override the bind address.

Binding to `0.0.0.0` makes the app reachable on available network interfaces; it does not by itself configure router port forwarding or publish the service on the public internet. The application currently has no user authentication or access control. Do not expose it to an untrusted network or the public internet without adding suitable authentication, HTTPS, request limits, and a production WSGI deployment.

## Adding ZIM archives

You can download archives using `download.sh` / `download.bat` or manually place `.zim` files into `zim_files`:

```text
the-great-box/
└── zim_files/
    ├── archive-one.zim
    └── archive-two.zim
```

The folder is created automatically if it does not exist. ZIM files are not included in the distributed ZIP.

Set `ZIM_DIR` to use a different archive directory.

### Archive navigation

Select an archive from the sidebar to open its main page. To open other articles, search the selected archive or choose the all-archives search scope and open a result. Article hyperlinks embedded in ZIM pages are disabled. Static resources such as stylesheets and images continue to load.

## Argos Translate setup

The `translate/index.json` file is included. It maps language codes to the expected Argos model package filenames.

Download model packages using `download.sh` / `download.bat` or copy existing `.argosmodel` files into `translate`. For example:

```text
translate/
├── index.json
├── translate-en_es-1_9.argosmodel
└── translate-es_en-1_9.argosmodel
```

The application registers local `.argosmodel` files during startup. Additional required packages are installed from that directory when a translation pair is first used.

Model package files are not included because they can be large. A language may appear in the language selector even when its model files are not present; translation for that language pair returns a missing-package error until the required files are supplied.

Set `ARGOS_PACKAGES_DIR` to use a different package directory.

## Ollama setup and model selection

1. Install and start Ollama separately.
2. Download at least one model, for example:

   ```bash
   ollama pull qwen3.8:27b
   ```

3. Start The Great Box.
4. Use the **AI Model** selector to refresh the model list and select an installed model.

The application retrieves installed models from Ollama's `/api/tags` endpoint. It does not pull models automatically. The selected model is saved to `data/ollama_settings.json` and is used by API research requests.

The web UI only provides model selection. AI prompts and answers are handled through the API; there is no AI chat panel in the interface.

Relevant environment variables:

| Variable | Default | Description |
|---|---|---|
| `OLLAMA_BASE_URL` | `http://localhost:11434` | Ollama server base URL |
| `OLLAMA_URL` | `<OLLAMA_BASE_URL>/api/chat` | Ollama chat endpoint |
| `OLLAMA_TAGS_URL` | `<OLLAMA_BASE_URL>/api/tags` | Installed-model listing endpoint |
| `OLLAMA_MODEL` | First installed model | Optional preferred model; it must exist in Ollama |
| `OLLAMA_TIMEOUT` | `600` | Request timeout in seconds |
| `OLLAMA_KEEP_ALIVE` | `30m` | Model keep-alive value |
| `OLLAMA_NUM_CTX` | `8192` | Context window passed to Ollama |
| `AGENT_MAX_STEPS` | `6` | Maximum research-agent tool cycles |

## API overview

| Method | Endpoint | Purpose |
|---|---|---|
| `GET` | `/` | Main application page |
| `GET` | `/api/files` | List ZIM archives |
| `GET` | `/api/search?q=...&scope=selected&filename=...` | Search one archive or all archives |
| `GET` | `/zim/<filename>/...` | Read an archive entry with article navigation links disabled |
| `GET` | `/api/languages` | List configured translation languages |
| `POST` | `/api/translate` | Translate text |
| `GET` | `/api/ollama/models` | List installed Ollama models and current selection |
| `POST` | `/api/ollama/model` | Select an installed Ollama model |
| `POST` | `/api/agent-search` | Run local AI archive research using the selected model |

### Select an Ollama model

Request:

```http
POST /api/ollama/model
Content-Type: application/json
```

```json
{
  "model": "qwen2.5:7b"
}
```

### Run AI archive research through the API

Request:

```http
POST /api/agent-search
Content-Type: application/json
```

```json
{
  "prompt": "What do the archives say about the history of printing?",
  "target_lang": "en"
}
```

Example using `curl`:

```bash
curl -X POST http://127.0.0.1:2015/api/agent-search \
  -H "Content-Type: application/json" \
  -d '{"prompt":"What do the archives say about the history of printing?","target_lang":"en"}'
```

The response contains the submitted prompt, target language, generated answer, and selected model. The agent searches the local ZIM archives, reads relevant articles, and cites archive filenames and article titles in its answer. The agent does not browse the public internet.

## Configuration

| Variable | Default | Description |
|---|---|---|
| `ZIM_DIR` | `./zim_files` | Directory containing ZIM files |
| `ARGOS_PACKAGES_DIR` | `./translate` | Directory containing the Argos language index and model packages |
| `HOST` | `0.0.0.0` | Flask bind address |
| `PORT` | `2015` | Flask port |
| `FLASK_DEBUG` | `0` | Enable Flask debug mode when set to `1`, `true`, or `yes` |
| `LOG_LEVEL` | `INFO` | Application logging level |

## Notes and limitations

- ZIM files and Argos model package files are intentionally excluded from the project archive.
- Ollama is an optional external service and is not bundled with this project.
- The AI research endpoint uses only the local ZIM archives available to the application.
- Article links in the viewer are disabled by design. Use archive selection and search results to access articles.
- Translation is available only when the required Argos model packages are installed.
- The built-in Flask server is intended for local or trusted-network use, not as a hardened public-internet deployment.

## Licenses

### Project License

This project (**The Great Box**) is licensed under the **GNU Affero General Public License v3.0 (AGPL-3.0)**. See the `LICENSE` file or <https://www.gnu.org/licenses/agpl-3.0.html> for full terms.

### Third-Party Software & Data Licenses

Downloaded data archives and external translation components are governed by their own respective licenses:

- **Argos Translate & Language Models:**
  - The Argos Translate library is licensed under the **MIT License** (or **CC0 / Public Domain** for various components).
  - Pre-trained `.argosmodel` packages (built on OpenNMT / CTranslate2) are generally distributed under **CC0 1.0 Universal (Public Domain)** or **MIT** terms depending on the underlying training corpus (such as Opus/ParaCrawl). Refer to the `metadata.json` inside each `.argosmodel` archive for exact model attribution.
- **ZIM Archives (distributed via Kiwix):**
  - **Wikimedia Projects** (*Wikipedia, Wikibooks, Wikisource, Wiktionary, Wikiversity, Wikivoyage*): Text content is licensed under **Creative Commons Attribution-ShareAlike 4.0 International (CC BY-SA 4.0)** (and/or **CC BY-SA 3.0**). Media files carry individual free licenses as noted on their source pages.
  - **Stack Overflow & Stack Exchange Network:** User-contributed content is licensed under **Creative Commons Attribution-ShareAlike (CC BY-SA)** — specifically **CC BY-SA 2.5**, **CC BY-SA 3.0**, or **CC BY-SA 4.0** depending on the post creation/edit date.
  - **iFixit:** Repair guides and community content are licensed under **Creative Commons Attribution-NonCommercial-ShareAlike 3.0 Unported (CC BY-NC-SA 3.0)**.
  - **Kiwix & `libzim`:** The ZIM format tooling and `libzim` reader library are licensed under the **GNU General Public License v2.0 or later (GPL-2.0+)** / **GPL-3.0**.