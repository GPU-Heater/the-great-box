let selectedZim = null;
let currentArticlePath = null;
let searchTimeout = null;
let languagesMap = {};

async function loadZimFiles() {
    const listElement = document.getElementById("zimList");

    try {
        const response = await fetch("/api/files");
        if (!response.ok) throw new Error(`HTTP ${response.status}`);

        const files = await response.json();
        listElement.replaceChildren();

        if (!files.length) {
            listElement.append(createEmptyState("No .zim files were found in the archive folder."));
            return;
        }

        for (const file of files) {
            const item = document.createElement("div");
            item.className = `zim-item ${selectedZim === file.filename ? "active" : ""}`;
            item.addEventListener("click", () => selectZim(file.filename, file.title));

            const title = document.createElement("div");
            title.className = "zim-title";
            title.textContent = file.title || file.filename;
            item.append(title);

            if (file.description) {
                const description = document.createElement("div");
                description.className = "zim-desc";
                description.textContent = file.description;
                item.append(description);
            }

            const tags = document.createElement("div");
            tags.className = "zim-meta-tags";
            const tagValues = [
                file.language ? `Language: ${file.language}` : "",
                file.date || "",
                file.publisher || "",
                `${file.size_mb} MB`
            ].filter(Boolean);

            for (const value of tagValues) {
                const tag = document.createElement("span");
                tag.className = "zim-tag";
                tag.textContent = value;
                tags.append(tag);
            }

            item.append(tags);
            listElement.append(item);
        }
    } catch (error) {
        listElement.replaceChildren(createEmptyState(`Failed to load archives: ${error.message}`));
    }
}

function createEmptyState(message) {
    const element = document.createElement("div");
    element.className = "empty-state";
    element.textContent = message;
    return element;
}

function selectZim(filename, title) {
    selectedZim = filename;
    currentArticlePath = null;

    document.getElementById("currentDocLabel").textContent = title || filename;

    loadZimFiles();
    loadCurrentFrame();
}

function buildArticleUrl(filename, entryPath) {
    const archivePart = encodeURIComponent(filename);
    if (!entryPath) return `/zim/${archivePart}/`;

    const encodedPath = entryPath
        .split("/")
        .map(segment => encodeURIComponent(segment))
        .join("/");
    return `/zim/${archivePart}/${encodedPath}`;
}

function loadCurrentFrame() {
    if (!selectedZim) return;
    document.getElementById("contentFrame").src = buildArticleUrl(selectedZim, currentArticlePath);
}

function openArticle(path, sourceFilename = null) {
    if (sourceFilename && sourceFilename !== selectedZim) {
        selectedZim = sourceFilename;
        loadZimFiles();
    }

    if (!selectedZim) return;
    currentArticlePath = path;
    document.getElementById("currentDocLabel").textContent = path;
    loadCurrentFrame();
}

function attachFrameSelectionListener() {
    const frame = document.getElementById("contentFrame");

    try {
        const frameDocument = frame.contentDocument || frame.contentWindow.document;
        if (!frameDocument) return;

        frameDocument.addEventListener("mouseup", () => {
            const selectedText = (frame.contentWindow.getSelection() || "").toString().trim();
            if (selectedText) {
                document.getElementById("trSourceText").value = selectedText;
                document.getElementById("trStatus").textContent = "Selected article text was copied to the translator.";
            }
        });

        const frameUrl = new URL(frame.contentWindow.location.href);
        const archivePrefix = selectedZim ? `/zim/${encodeURIComponent(selectedZim)}/` : "";
        if (archivePrefix && frameUrl.pathname.startsWith(archivePrefix)) {
            currentArticlePath = decodeURIComponent(frameUrl.pathname.slice(archivePrefix.length));
        }

        const documentTitle = frameDocument.title || currentArticlePath || selectedZim;
        if (documentTitle) {
            document.getElementById("currentDocLabel").textContent = documentTitle;
        }
    } catch (error) {
        console.warn("Could not inspect the current article frame:", error);
    }
}

function onSearchScopeChange() {
    const scope = document.getElementById("searchScope").value;
    if (scope === "selected" && !selectedZim) {
        document.getElementById("searchResults").replaceChildren(
            createEmptyState('Select a ZIM archive or switch to "Search All ZIM Archives".')
        );
        return;
    }
    triggerSearchNow();
}

function handleSearch() {
    clearTimeout(searchTimeout);
    searchTimeout = setTimeout(triggerSearchNow, 300);
}

async function triggerSearchNow() {
    const query = document.getElementById("searchInput").value.trim();
    const scope = document.getElementById("searchScope").value;
    const resultsElement = document.getElementById("searchResults");

    if (!query) {
        resultsElement.replaceChildren(createEmptyState("Enter a search query..."));
        return;
    }

    if (scope === "selected" && !selectedZim) {
        resultsElement.replaceChildren(createEmptyState("Select a ZIM archive first."));
        return;
    }

    resultsElement.replaceChildren(createEmptyState("Searching archives..."));

    const parameters = new URLSearchParams({ q: query, scope });
    if (scope === "selected") parameters.set("filename", selectedZim);

    try {
        const response = await fetch(`/api/search?${parameters.toString()}`);
        const data = await response.json();

        if (!response.ok) {
            throw new Error(data.error || "Search failed.");
        }

        resultsElement.replaceChildren();
        if (!data.length) {
            resultsElement.append(createEmptyState("No matching articles were found."));
            return;
        }

        for (const result of data) {
            const item = document.createElement("button");
            item.type = "button";
            item.className = "result-item";
            item.addEventListener("click", () => openArticle(result.path, result.filename));

            const title = document.createElement("span");
            title.textContent = result.title;
            item.append(title);

            if (scope === "all") {
                const archiveBadge = document.createElement("span");
                archiveBadge.className = "result-zim-badge";
                archiveBadge.textContent = result.filename;
                item.append(archiveBadge);
            }

            resultsElement.append(item);
        }
    } catch (error) {
        resultsElement.replaceChildren(createEmptyState(`Search request failed: ${error.message}`));
    }
}

async function reloadLanguages(forceReload = false) {
    const url = forceReload ? "/api/languages?reload=1" : "/api/languages";

    try {
        const response = await fetch(url);
        if (!response.ok) throw new Error(`HTTP ${response.status}`);
        const data = await response.json();
        languagesMap = data.languages || {};

        const languageCount = Object.keys(languagesMap).length + (languagesMap.en ? 0 : 1);
        document.getElementById("modelsInfo").textContent =
            `${languageCount} languages / ${(data.models || []).length} local packages`;

        const sourceSelect = document.getElementById("trSrcLang");
        const targetSelect = document.getElementById("trTgtLang");
        const previousSource = sourceSelect.value;
        const previousTarget = targetSelect.value;

        for (const select of [sourceSelect, targetSelect]) {
            select.replaceChildren();
            select.add(new Option("English (en)", "en"));
        }

        for (const code of Object.keys(languagesMap).sort()) {
            if (code === "en") continue;
            const name = languagesMap[code].langname || code;
            const label = `${name} (${code})`;
            sourceSelect.add(new Option(label, code));
            targetSelect.add(new Option(label, code));
        }

        sourceSelect.value = previousSource || "en";
        targetSelect.value = previousTarget || (languagesMap.tr ? "tr" : "en");
    } catch (error) {
        document.getElementById("modelsInfo").textContent = "Language index unavailable";
        document.getElementById("trStatus").textContent = `Could not load languages: ${error.message}`;
    }
}

function swapLanguages() {
    const sourceSelect = document.getElementById("trSrcLang");
    const targetSelect = document.getElementById("trTgtLang");
    const temporaryValue = sourceSelect.value;
    sourceSelect.value = targetSelect.value;
    targetSelect.value = temporaryValue;
}

function clearTranslator() {
    document.getElementById("trSourceText").value = "";
    document.getElementById("trResultText").value = "";
    document.getElementById("trStatus").textContent = "Ready";
}

async function copyTranslation() {
    const text = document.getElementById("trResultText").value;
    if (!text) return;

    try {
        await navigator.clipboard.writeText(text);
        document.getElementById("trStatus").textContent = "Copied to clipboard.";
    } catch (error) {
        document.getElementById("trStatus").textContent = `Clipboard access failed: ${error.message}`;
    }
}

async function executePairRequest(text, source, target, viaEnglish) {
    const button = document.getElementById("btnDoTranslate");
    const status = document.getElementById("trStatus");
    const output = document.getElementById("trResultText");

    if (!text.trim()) {
        output.value = "";
        status.textContent = "Enter text to translate.";
        return;
    }

    button.disabled = true;
    status.textContent = `Translating (${source} → ${target})...`;

    try {
        const response = await fetch("/api/translate", {
            method: "POST",
            headers: { "Content-Type": "application/json" },
            body: JSON.stringify({
                text,
                source,
                target,
                via_english: viaEnglish
            })
        });
        const data = await response.json();

        if (!response.ok) {
            throw new Error(data.error || "Translation failed.");
        }

        output.value = data.translated_text || "";
        status.textContent = "Translation complete.";
    } catch (error) {
        status.textContent = `Error: ${error.message}`;
    } finally {
        button.disabled = false;
    }
}

function runPairTranslation() {
    const text = document.getElementById("trSourceText").value;
    const source = document.getElementById("trSrcLang").value;
    const target = document.getElementById("trTgtLang").value;
    const viaEnglish = document.getElementById("trViaEn").checked;
    executePairRequest(text, source, target, viaEnglish);
}

async function loadOllamaModels() {
    const select = document.getElementById("ollamaModel");
    const status = document.getElementById("ollamaStatus");
    select.replaceChildren(new Option("Loading installed models...", ""));

    try {
        const response = await fetch("/api/ollama/models");
        const data = await response.json();

        if (!response.ok) {
            throw new Error(data.error || "Ollama is not available.");
        }

        select.replaceChildren();
        const models = data.models || [];

        if (!models.length) {
            select.add(new Option("No local models found", ""));
            status.textContent = "No models found";
            return;
        }

        for (const model of models) {
            select.add(new Option(model.name, model.name));
        }

        select.value = data.selected_model || models[0].name;
        status.textContent = `${models.length} installed model(s)`;
    } catch (error) {
        select.replaceChildren(new Option("Ollama unavailable", ""));
        status.textContent = "Ollama unavailable";
    }
}

async function selectOllamaModel() {
    const model = document.getElementById("ollamaModel").value;
    if (!model) return;

    const status = document.getElementById("ollamaStatus");
    try {
        const response = await fetch("/api/ollama/model", {
            method: "POST",
            headers: { "Content-Type": "application/json" },
            body: JSON.stringify({ model })
        });
        const data = await response.json();

        if (!response.ok) throw new Error(data.error || "Could not select the model.");
        status.textContent = `Selected: ${data.selected_model}`;
    } catch (error) {
        status.textContent = "Model selection failed";
        await loadOllamaModels();
    }
}

document.getElementById("ollamaModel").addEventListener("change", selectOllamaModel);

loadZimFiles();
reloadLanguages(false);
loadOllamaModels();
