// ==UserScript==
// @name WTR Lab Title Blur
// @description Blurs chapter titles on WTR-Lab.com as spoilers to prevent being spoiled. Titles remain blurred by default and are revealed on click/tap or keyboard activation, with full mobile and desktop support.
// @version 1.0.1
// @author MasuRii
// @supportURL https://github.com/MasuRii/wtr-lab-title-blur/issues
// @match https://wtr-lab.com/en/novel/*/*/*
// @match https://wtr-lab.com/*/novel/*/*/*
// @match https://wtr-lab.com/novel/*/*/*
// @grant GM_registerMenuCommand
// @grant GM_getValue
// @grant GM_setValue
// @homepageURL https://github.com/MasuRii/wtr-lab-title-blur
// @icon https://www.google.com/s2/favicons?sz=64&domain=wtr-lab.com
// @license MIT
// @namespace http://tampermonkey.net/
// @run-at document-start
// @downloadURL https://update.greasyfork.org/scripts/593765/WTR%20Lab%20Title%20Blur.user.js
// @updateURL https://update.greasyfork.org/scripts/593765/WTR%20Lab%20Title%20Blur.meta.js
// ==/UserScript==

/******/ (() => { // webpackBootstrap
/******/ 	"use strict";
/******/ 	var __webpack_modules__ = ({

/***/ "./src/modules/config.ts"
/*!*******************************!*\
  !*** ./src/modules/config.ts ***!
  \*******************************/
(__unused_webpack_module, __webpack_exports__, __webpack_require__) {

__webpack_require__.r(__webpack_exports__);
/* harmony export */ __webpack_require__.d(__webpack_exports__, {
/* harmony export */   BLUR_CLASS: () => (/* binding */ BLUR_CLASS),
/* harmony export */   CHAPTER_LINE_SELECTOR: () => (/* binding */ CHAPTER_LINE_SELECTOR),
/* harmony export */   CHAPTER_TITLE_SELECTOR: () => (/* binding */ CHAPTER_TITLE_SELECTOR),
/* harmony export */   CONTENT_SELECTORS: () => (/* binding */ CONTENT_SELECTORS),
/* harmony export */   ENABLED_STORAGE_KEY: () => (/* binding */ ENABLED_STORAGE_KEY),
/* harmony export */   LOGGING_STORAGE_KEY: () => (/* binding */ LOGGING_STORAGE_KEY),
/* harmony export */   PROCESSED_MARKER: () => (/* binding */ PROCESSED_MARKER),
/* harmony export */   REVEALED_CLASS: () => (/* binding */ REVEALED_CLASS),
/* harmony export */   TITLE_SELECTORS: () => (/* binding */ TITLE_SELECTORS)
/* harmony export */ });
/**
 * Shared constants for WTR Lab Title Blur (chapter-title spoiler).
 */
/** Primary target: the span that holds the chapter title inside chapter-container. */
const CHAPTER_TITLE_SELECTOR = ".chapter-container span.text-2xl, .chapter-wrap span.text-2xl";
/** Rendered title doubles inside the chapter body (visible line leaks). */
const CHAPTER_LINE_SELECTOR = ".chapter-body .wtr-line[data-line=\"0\"], .chapter-body .wtr-line[data-line=\"1\"], .wtr-line.pr-line-array[data-line=\"0\"], .wtr-line.pr-line-array[data-line=\"1\"]";
/** Fallback / broader title selectors (covers theme variants). */
const TITLE_SELECTORS = [
    ".chapter-container .text-2xl",
    ".chapter-wrap .text-2xl",
    ".chapter-container span.text-2xl",
    "[id^=\"chapter-\"] span.text-2xl",
    ".chapter-body .wtr-line[data-line=\"0\"]",
    ".chapter-body .wtr-line[data-line=\"1\"]",
    ".wtr-line.pr-line-array[data-line=\"0\"]",
    ".wtr-line.pr-line-array[data-line=\"1\"]",
].join(", ");
/**
 * Broader selectors whose injection signals new chapter content during SPA
 * navigation. Mirrors term-replacer/uncensor coverage.
 */
const CONTENT_SELECTORS = [
    ".chapter-container",
    ".chapter-tracker",
    ".chapter-wrap",
    ".chapter-body",
    ".text-2xl",
    ".wtr-line",
].join(", ");
/** Data attribute marking a chapter title already wrapped/processed. */
const PROCESSED_MARKER = "data-title-blur-processed";
/** CSS classes for spoiler states. */
const BLUR_CLASS = "wtr-title-blur";
const REVEALED_CLASS = "wtr-title-revealed";
/** Storage keys. */
const ENABLED_STORAGE_KEY = "wtrLabTitleBlur_enabled";
const LOGGING_STORAGE_KEY = "wtrLabTitleBlur_loggingEnabled";


/***/ },

/***/ "./src/modules/logger.ts"
/*!*******************************!*\
  !*** ./src/modules/logger.ts ***!
  \*******************************/
(__unused_webpack_module, __webpack_exports__, __webpack_require__) {

__webpack_require__.r(__webpack_exports__);
/* harmony export */ __webpack_require__.d(__webpack_exports__, {
/* harmony export */   isLoggingEnabled: () => (/* binding */ isLoggingEnabled),
/* harmony export */   log: () => (/* binding */ log),
/* harmony export */   logGroup: () => (/* binding */ logGroup),
/* harmony export */   logGroupEnd: () => (/* binding */ logGroupEnd),
/* harmony export */   logWarn: () => (/* binding */ logWarn),
/* harmony export */   toggleLogging: () => (/* binding */ toggleLogging)
/* harmony export */ });
/* harmony import */ var _config__WEBPACK_IMPORTED_MODULE_0__ = __webpack_require__(/*! ./config */ "./src/modules/config.ts");
/**
 * Debug logging helper for WTR Lab Title Blur.
 */

let loggingEnabled = GM_getValue(_config__WEBPACK_IMPORTED_MODULE_0__.LOGGING_STORAGE_KEY, false);
function isLoggingEnabled() {
    return loggingEnabled;
}
function toggleLogging() {
    loggingEnabled = !loggingEnabled;
    GM_setValue(_config__WEBPACK_IMPORTED_MODULE_0__.LOGGING_STORAGE_KEY, loggingEnabled);
    alert(`WTR Lab Title Blur logging is now ${loggingEnabled ? "ENABLED" : "DISABLED"}.`);
}
const PREFIX = "WTR Lab Title Blur";
function log(message, ...args) {
    if (!loggingEnabled) {
        return;
    }
    console.log(`[${PREFIX}] ${message}`, ...args);
}
function logGroup(label) {
    if (!loggingEnabled) {
        return;
    }
    console.groupCollapsed(`[${PREFIX}] ${label}`);
}
function logGroupEnd() {
    if (!loggingEnabled) {
        return;
    }
    console.groupEnd();
}
function logWarn(message, ...args) {
    console.warn(`[${PREFIX}] ${message}`, ...args);
}


/***/ },

/***/ "./src/modules/titleBlur.ts"
/*!**********************************!*\
  !*** ./src/modules/titleBlur.ts ***!
  \**********************************/
(__unused_webpack_module, __webpack_exports__, __webpack_require__) {

__webpack_require__.r(__webpack_exports__);
/* harmony export */ __webpack_require__.d(__webpack_exports__, {
/* harmony export */   clearAllBlurs: () => (/* binding */ clearAllBlurs),
/* harmony export */   ensureInitialStyles: () => (/* binding */ ensureInitialStyles),
/* harmony export */   isNovelChapterPage: () => (/* binding */ isNovelChapterPage),
/* harmony export */   observeTitleMutations: () => (/* binding */ observeTitleMutations),
/* harmony export */   processAllVisibleTitles: () => (/* binding */ processAllVisibleTitles),
/* harmony export */   reprocessAfterEnable: () => (/* binding */ reprocessAfterEnable)
/* harmony export */ });
/* harmony import */ var _config__WEBPACK_IMPORTED_MODULE_0__ = __webpack_require__(/*! ./config */ "./src/modules/config.ts");
/* harmony import */ var _logger__WEBPACK_IMPORTED_MODULE_1__ = __webpack_require__(/*! ./logger */ "./src/modules/logger.ts");
/**
 * DOM engine for WTR Lab Title Blur (chapter-title spoiler).
 *
 * Blurs chapter titles by default and reveals them on click/tap or keyboard
 * activation (Enter/Space). Covers two render locations:
 *  1) Header badge `.chapter-container span.text-2xl` (often `<b>#N</b> Title`)
 *  2) Chapter-body leak lines `.wtr-line[data-line="0"|"1"]` e.g.
 *     `Chapter 252: <span class="text-patch">Catachan Wolf</span>` — duplicated
 *     inside `.chapter-body` / `.wtr-line.pr-line-array`. Only the spoiler
 *     suffix after `Chapter N:` is blurred; the `Chapter N:` label stays clear.
 * Keeps the chapter number (`<b>#254</b>` or `Chapter 252:`) unblurred when
 * present and wraps only the title text in a spoiler span. Works on desktop
 * and Android via native `click` synthesis plus `keydown` support.
 *
 * Compatibility:
 *  - Unique marker `data-title-blur-processed` distinct from other WTR scripts.
 *  - Style id `wtr-title-blur-style` distinct.
 *  - Preserves `<span class="text-patch">` and other inline nodes by moving
 *    DOM nodes rather than rewriting innerHTML.
 *  - Text-patch popover is preserved: when blurred a click reveals the spoiler;
 *    when revealed a click on `.text-patch` opens its dictionary popover.
 *  - MutationObserver + history hooks for SPA navigation.
 */


/** URL guard: strictly novel chapter pages. */
function isNovelChapterPage(url = window.location.href) {
    try {
        const u = new URL(url);
        if (!u.hostname.endsWith("wtr-lab.com")) {
            return false;
        }
        const parts = u.pathname.split("/").filter(Boolean);
        const novelIdx = parts.indexOf("novel");
        if (novelIdx === -1) {
            const serieIdx = parts.findIndex((p) => /^serie-\d+$/.test(p));
            if (serieIdx === -1) {
                return false;
            }
            return parts.length >= serieIdx + 3;
        }
        return parts.length >= novelIdx + 4;
    }
    catch {
        return false;
    }
}
const STYLE_ID = "wtr-title-blur-style";
function ensureStylesInjected() {
    if (document.getElementById(STYLE_ID)) {
        return;
    }
    const css = `
.${_config__WEBPACK_IMPORTED_MODULE_0__.BLUR_CLASS} {
    filter: blur(8px) !important;
    -webkit-filter: blur(8px) !important;
    user-select: none;
    -webkit-user-select: none;
    cursor: pointer;
    transition: filter 0.2s ease, -webkit-filter 0.2s ease;
    display: inline;
    border-radius: 4px;
    padding: 0 2px;
    outline: none;
}
.${_config__WEBPACK_IMPORTED_MODULE_0__.BLUR_CLASS}.${_config__WEBPACK_IMPORTED_MODULE_0__.REVEALED_CLASS} {
    filter: none !important;
    -webkit-filter: none !important;
    user-select: text;
    -webkit-user-select: text;
    cursor: pointer;
}
.${_config__WEBPACK_IMPORTED_MODULE_0__.BLUR_CLASS}:hover,
.${_config__WEBPACK_IMPORTED_MODULE_0__.BLUR_CLASS}:focus {
    filter: blur(6px) !important;
    -webkit-filter: blur(6px) !important;
}
.${_config__WEBPACK_IMPORTED_MODULE_0__.BLUR_CLASS}.${_config__WEBPACK_IMPORTED_MODULE_0__.REVEALED_CLASS}:hover,
.${_config__WEBPACK_IMPORTED_MODULE_0__.BLUR_CLASS}.${_config__WEBPACK_IMPORTED_MODULE_0__.REVEALED_CLASS}:focus {
    filter: none !important;
    -webkit-filter: none !important;
}
.${_config__WEBPACK_IMPORTED_MODULE_0__.BLUR_CLASS}:focus-visible {
    outline: 2px solid currentColor;
    outline-offset: 2px;
}
@media (hover: none) {
    .${_config__WEBPACK_IMPORTED_MODULE_0__.BLUR_CLASS}:hover {
        filter: blur(8px) !important;
        -webkit-filter: blur(8px) !important;
    }
}
/* Instant pre-hide: blur raw titles before JS wraps them, so SPA navigation never flashes spoiler.
   After wrapping, the host gets data-title-blur-processed and loses this rule; the inner
   .wtr-title-blur wrapper keeps the spoiler hidden with precise prefix preservation. */
.chapter-container .text-2xl:not([${_config__WEBPACK_IMPORTED_MODULE_0__.PROCESSED_MARKER}]),
.chapter-wrap .text-2xl:not([${_config__WEBPACK_IMPORTED_MODULE_0__.PROCESSED_MARKER}]),
.chapter-body .wtr-line[data-line="0"]:not([${_config__WEBPACK_IMPORTED_MODULE_0__.PROCESSED_MARKER}]),
.chapter-body .wtr-line[data-line="1"]:not([${_config__WEBPACK_IMPORTED_MODULE_0__.PROCESSED_MARKER}]),
.wtr-line.pr-line-array[data-line="0"]:not([${_config__WEBPACK_IMPORTED_MODULE_0__.PROCESSED_MARKER}]),
.wtr-line.pr-line-array[data-line="1"]:not([${_config__WEBPACK_IMPORTED_MODULE_0__.PROCESSED_MARKER}]) {
    filter: blur(8px) !important;
    -webkit-filter: blur(8px) !important;
    transition: filter 0.15s ease;
}
`;
    const style = document.createElement("style");
    style.id = STYLE_ID;
    style.textContent = css;
    // At document-start head may not exist yet — fall back to documentElement for early injection.
    (document.head || document.documentElement).appendChild(style);
}
function toggleReveal(wrapper) {
    const isRevealed = wrapper.classList.contains(_config__WEBPACK_IMPORTED_MODULE_0__.REVEALED_CLASS);
    if (isRevealed) {
        wrapper.classList.remove(_config__WEBPACK_IMPORTED_MODULE_0__.REVEALED_CLASS);
        wrapper.setAttribute("aria-pressed", "false");
        wrapper.setAttribute("aria-label", "Spoiler: click to reveal chapter title");
    }
    else {
        wrapper.classList.add(_config__WEBPACK_IMPORTED_MODULE_0__.REVEALED_CLASS);
        wrapper.setAttribute("aria-pressed", "true");
        wrapper.setAttribute("aria-label", "Spoiler revealed: click to hide chapter title");
    }
    ;(0,_logger__WEBPACK_IMPORTED_MODULE_1__.log)(`Title ${isRevealed ? "hidden" : "revealed"}`);
}
function attachRevealListeners(wrapper) {
    // Avoid double-binding via dataset flag
    if (wrapper.getAttribute("data-blur-listeners") === "true") {
        return;
    }
    wrapper.setAttribute("data-blur-listeners", "true");
    const onClick = (e) => {
        const target = e.target;
        const isPatchClick = !!target?.closest?.(".text-patch");
        const isRevealed = wrapper.classList.contains(_config__WEBPACK_IMPORTED_MODULE_0__.REVEALED_CLASS);
        // When revealed, let .text-patch clicks open its dictionary popover instead of re-hiding.
        if (isPatchClick && isRevealed) {
            return;
        }
        e.preventDefault();
        e.stopPropagation();
        toggleReveal(wrapper);
    };
    const onKeyDown = (e) => {
        if (e.key === "Enter" || e.key === " " || e.key === "Spacebar") {
            e.preventDefault();
            e.stopPropagation();
            toggleReveal(wrapper);
        }
    };
    wrapper.addEventListener("click", onClick);
    wrapper.addEventListener("keydown", onKeyDown);
    // Touch: click already synthesized, but adding touchend with passive false ensures
    // immediate feedback on some Android WebViews without waiting for 300ms.
    // We guard against double-toggle by checking that click will also fire.
    // To avoid double, we only handle touchend if the last interaction was touch and not yet handled.
    // Simplest: listen to pointerup which covers both mouse and touch.
    const onPointerUp = (e) => {
        if (e.pointerType === "touch") {
            // Let click handle it; prevent duplicate by doing nothing here.
            // We keep this hook for future extensibility.
        }
    };
    wrapper.addEventListener("pointerup", onPointerUp);
}
function isWtrLineElement(el) {
    return el.classList.contains("wtr-line") || el.hasAttribute("data-line");
}
function resetTitleState() {
    // Called on SPA navigation before re-blurring: unwrap existing spoilers and drop the
    // :not([data-title-blur-processed]) pre-hide guard so the next process can re-hide
    // the *new* title content even when WTR reuses the same DOM node for the next chapter.
    document.querySelectorAll(`.${_config__WEBPACK_IMPORTED_MODULE_0__.BLUR_CLASS}`).forEach((el) => {
        const wrapper = el;
        const parentTitle = wrapper.closest(_config__WEBPACK_IMPORTED_MODULE_0__.TITLE_SELECTORS);
        if (parentTitle && wrapper !== parentTitle) {
            const parent = wrapper.parentElement;
            if (parent) {
                while (wrapper.firstChild) {
                    parent.insertBefore(wrapper.firstChild, wrapper);
                }
                wrapper.remove();
            }
        }
        else {
            wrapper.classList.remove(_config__WEBPACK_IMPORTED_MODULE_0__.BLUR_CLASS, _config__WEBPACK_IMPORTED_MODULE_0__.REVEALED_CLASS);
            wrapper.removeAttribute("role");
            wrapper.removeAttribute("aria-pressed");
            wrapper.removeAttribute("aria-label");
            wrapper.removeAttribute("data-blur-listeners");
        }
    });
    document.querySelectorAll(`[${_config__WEBPACK_IMPORTED_MODULE_0__.PROCESSED_MARKER}]`).forEach((el) => {
        el.removeAttribute(_config__WEBPACK_IMPORTED_MODULE_0__.PROCESSED_MARKER);
    });
}
function wrapWtrLineTitle(lineEl) {
    // Keep "Chapter 250"/"Chapter 250:" prefix visible, blur the suffix. Must survive
    // term-replacer fragmentation where "Chapter" is a .text-patch and the number is a
    // separate text node, and the suffix itself may start with another patch.
    //
    // Strict: only blur when the line *starts* with a chapter marker. Earlier logic
    // fell back to blurring the entire wtr-line when no "Chapter N" marker was found,
    // which turned normal story content on data-line="1" (e.g. `"Nation of Disorder",
    // 4th-layer Space.`) into a spoiler false-positive (see issue example).
    // Valid title leaks are always "Chapter 526: <title>" (or without colon / with
    // dash) at column 0; body content never starts that way, so an anchored regex
    // eliminates the false positive while preserving both reported true positives:
    //  - `.wtr-line[data-line="0"]` → "chapter 526: Luther, Who Defied ..."
    //  - `.text-2xl` header       → "<b>#534</b> Chapter 526 Luther ..." (header path)
    const full = lineEl.textContent ?? "";
    if (!full.trim()) {
        lineEl.setAttribute(_config__WEBPACK_IMPORTED_MODULE_0__.PROCESSED_MARKER, "true");
        return false;
    }
    // Anchored to line start (allow leading whitespace injected by patches). Accept
    // ASCII colon ":", full-width "：", hyphen/dash variants. Covers:
    // "Chapter 250: Golden Garuda" / "Chapter 250 Golden Garuda" /
    // "Chapter 250 - Golden Garuda" / "Chapter 250：Title"
    const m = full.match(/^\s*Chapter\s*\d+\s*[:：\-–—]?\s*/i);
    if (!m || m.index === undefined || m.index !== 0) {
        lineEl.setAttribute(_config__WEBPACK_IMPORTED_MODULE_0__.PROCESSED_MARKER, "true");
        return false;
    }
    const prefixEnd = m.index + m[0].length;
    if (prefixEnd >= full.length || !full.slice(prefixEnd).trim()) {
        lineEl.setAttribute(_config__WEBPACK_IMPORTED_MODULE_0__.PROCESSED_MARKER, "true");
        return false;
    }
    return wrapWtrLineAtOffset(lineEl, prefixEnd);
}
function wrapWtrLineAtOffset(lineEl, prefixEnd) {
    const fullLen = (lineEl.textContent ?? "").length;
    if (prefixEnd <= 0) {
        // Fallback: wrap entire line content as spoiler (used when prefix not found)
        const wrapper = document.createElement("span");
        wrapper.className = _config__WEBPACK_IMPORTED_MODULE_0__.BLUR_CLASS;
        wrapper.setAttribute("role", "button");
        wrapper.setAttribute("tabindex", "0");
        wrapper.setAttribute("aria-pressed", "false");
        wrapper.setAttribute("aria-label", "Spoiler: click to reveal chapter title");
        wrapper.title = "Click to reveal chapter title";
        const frag = document.createDocumentFragment();
        while (lineEl.firstChild) {
            frag.appendChild(lineEl.firstChild);
        }
        if (!frag.textContent?.trim()) {
            // nothing to blur
            while (frag.firstChild)
                lineEl.appendChild(frag.firstChild);
            lineEl.setAttribute(_config__WEBPACK_IMPORTED_MODULE_0__.PROCESSED_MARKER, "true");
            return false;
        }
        wrapper.appendChild(frag);
        lineEl.appendChild(wrapper);
        attachRevealListeners(wrapper);
        lineEl.setAttribute(_config__WEBPACK_IMPORTED_MODULE_0__.PROCESSED_MARKER, "true");
        (0,_logger__WEBPACK_IMPORTED_MODULE_1__.log)(`Wrapped wtr-line fallback entire: ${wrapper.textContent?.trim().slice(0, 60) ?? ""}`);
        return true;
    }
    if (prefixEnd >= fullLen) {
        lineEl.setAttribute(_config__WEBPACK_IMPORTED_MODULE_0__.PROCESSED_MARKER, "true");
        return false;
    }
    // Locate DOM text node/offset for prefixEnd via TreeWalker on flattened text.
    let acc = 0;
    let splitNode = null;
    let splitOffset = 0;
    const walker = document.createTreeWalker(lineEl, NodeFilter.SHOW_TEXT);
    let cur = walker.nextNode();
    while (cur) {
        const t = cur;
        const len = t.data.length;
        if (acc + len >= prefixEnd) {
            splitNode = t;
            splitOffset = prefixEnd - acc;
            break;
        }
        acc += len;
        cur = walker.nextNode();
    }
    if (!splitNode) {
        lineEl.setAttribute(_config__WEBPACK_IMPORTED_MODULE_0__.PROCESSED_MARKER, "true");
        return false;
    }
    const wrapper = document.createElement("span");
    wrapper.className = _config__WEBPACK_IMPORTED_MODULE_0__.BLUR_CLASS;
    wrapper.setAttribute("role", "button");
    wrapper.setAttribute("tabindex", "0");
    wrapper.setAttribute("aria-pressed", "false");
    wrapper.setAttribute("aria-label", "Spoiler: click to reveal chapter title");
    wrapper.title = "Click to reveal chapter title";
    try {
        const range = document.createRange();
        range.setStart(splitNode, splitOffset);
        const last = lineEl.lastChild;
        if (last) {
            range.setEndAfter(last);
        }
        else {
            range.setEnd(splitNode, splitNode.data.length);
        }
        const frag = range.extractContents();
        if (!frag.textContent?.trim() || frag.childNodes.length === 0) {
            lineEl.setAttribute(_config__WEBPACK_IMPORTED_MODULE_0__.PROCESSED_MARKER, "true");
            return false;
        }
        wrapper.appendChild(frag);
        // Insert wrapper at the split point — after the remaining prefix. Appending to lineEl
        // works because the range extraction left only prefix nodes in lineEl, so the wrapper
        // as last child lands exactly after the prefix (even when prefix ends inside a nested patch).
        lineEl.appendChild(wrapper);
    }
    catch {
        lineEl.setAttribute(_config__WEBPACK_IMPORTED_MODULE_0__.PROCESSED_MARKER, "true");
        return false;
    }
    if (!wrapper.textContent?.trim()) {
        wrapper.remove();
        lineEl.setAttribute(_config__WEBPACK_IMPORTED_MODULE_0__.PROCESSED_MARKER, "true");
        return false;
    }
    attachRevealListeners(wrapper);
    lineEl.setAttribute(_config__WEBPACK_IMPORTED_MODULE_0__.PROCESSED_MARKER, "true");
    (0,_logger__WEBPACK_IMPORTED_MODULE_1__.log)(`Wrapped wtr-line title suffix: ${wrapper.textContent?.trim().slice(0, 60) ?? ""}`);
    return true;
}
function wrapTitleElement(titleEl) {
    if (!(titleEl instanceof HTMLElement)) {
        return false;
    }
    // Handle SPA reuse: same DOM node reused for next chapter still carries
    // data-title-blur-processed from previous chapter. If the marker exists
    // but the node no longer contains a blur wrapper (or has new unblurred
    // content after <b> outside the wrapper), drop the stale marker and re-wrap.
    if (titleEl.hasAttribute(_config__WEBPACK_IMPORTED_MODULE_0__.PROCESSED_MARKER)) {
        const hasWrapper = !!titleEl.querySelector(`.${_config__WEBPACK_IMPORTED_MODULE_0__.BLUR_CLASS}`) || titleEl.classList.contains(_config__WEBPACK_IMPORTED_MODULE_0__.BLUR_CLASS);
        if (!hasWrapper) {
            titleEl.removeAttribute(_config__WEBPACK_IMPORTED_MODULE_0__.PROCESSED_MARKER);
        }
        else if (!isWtrLineElement(titleEl)) {
            const bEl = titleEl.querySelector("b");
            if (bEl) {
                // Check for unblurred nodes after <b> that are outside any blur wrapper.
                let cur = bEl.nextSibling;
                let hasOutside = false;
                while (cur) {
                    if (cur.nodeType === Node.ELEMENT_NODE && cur.classList.contains(_config__WEBPACK_IMPORTED_MODULE_0__.BLUR_CLASS)) {
                        cur = cur.nextSibling;
                        continue;
                    }
                    const txt = cur.textContent ?? "";
                    if (txt.trim().length > 0) {
                        hasOutside = true;
                        break;
                    }
                    cur = cur.nextSibling;
                }
                if (hasOutside) {
                    // Unwrap the stale wrapper so we can re-wrap the fresh title.
                    const existing = titleEl.querySelector(`.${_config__WEBPACK_IMPORTED_MODULE_0__.BLUR_CLASS}`);
                    if (existing && existing.parentElement === titleEl) {
                        while (existing.firstChild) {
                            titleEl.insertBefore(existing.firstChild, existing);
                        }
                        existing.remove();
                    }
                    titleEl.removeAttribute(_config__WEBPACK_IMPORTED_MODULE_0__.PROCESSED_MARKER);
                }
                else {
                    return false;
                }
            }
            else {
                return false;
            }
        }
        else {
            return false;
        }
    }
    // Avoid re-processing if already contains our blur wrapper (freshly wrapped this tick)
    if (titleEl.querySelector(`.${_config__WEBPACK_IMPORTED_MODULE_0__.BLUR_CLASS}`)) {
        titleEl.setAttribute(_config__WEBPACK_IMPORTED_MODULE_0__.PROCESSED_MARKER, "true");
        return false;
    }
    // Ensure styles exist before wrapping
    ensureStylesInjected();
    if (isWtrLineElement(titleEl)) {
        return wrapWtrLineTitle(titleEl);
    }
    const bEl = titleEl.querySelector("b");
    // If titleEl itself already has blur class (fallback case where no <b>), skip
    if (titleEl.classList.contains(_config__WEBPACK_IMPORTED_MODULE_0__.BLUR_CLASS)) {
        titleEl.setAttribute(_config__WEBPACK_IMPORTED_MODULE_0__.PROCESSED_MARKER, "true");
        return false;
    }
    if (bEl) {
        // Check if there is content after <b>
        let hasContentAfter = false;
        let sibling = bEl.nextSibling;
        while (sibling) {
            const text = sibling.textContent ?? "";
            if (text.trim().length > 0 || (sibling.nodeType === Node.ELEMENT_NODE && sibling.textContent?.trim())) {
                hasContentAfter = true;
                break;
            }
            sibling = sibling.nextSibling;
        }
        if (!hasContentAfter) {
            // Header exists but title text not yet injected (SPA lazy). Don't mark
            // so pre-hide CSS keeps it blurred and next mutation can wrap it.
            return false;
        }
        // Create spoiler wrapper and move nodes after <b> into it
        const wrapper = document.createElement("span");
        wrapper.className = _config__WEBPACK_IMPORTED_MODULE_0__.BLUR_CLASS;
        wrapper.setAttribute("role", "button");
        wrapper.setAttribute("tabindex", "0");
        wrapper.setAttribute("aria-pressed", "false");
        wrapper.setAttribute("aria-label", "Spoiler: click to reveal chapter title");
        wrapper.title = "Click to reveal chapter title";
        // Collect nodes after <b> (snapshot to avoid live mutation issues)
        const nodesToMove = [];
        let cur = bEl.nextSibling;
        while (cur) {
            nodesToMove.push(cur);
            cur = cur.nextSibling;
        }
        for (const n of nodesToMove) {
            wrapper.appendChild(n);
        }
        // Insert wrapper after <b>
        bEl.insertAdjacentElement("afterend", wrapper);
        attachRevealListeners(wrapper);
        titleEl.setAttribute(_config__WEBPACK_IMPORTED_MODULE_0__.PROCESSED_MARKER, "true");
        (0,_logger__WEBPACK_IMPORTED_MODULE_1__.log)(`Wrapped title with <b> prefix: ${wrapper.textContent?.trim().slice(0, 60) ?? ""}`);
        return true;
    }
    // Fallback: no <b> found — blur the entire title element
    // We apply blur class directly to titleEl and make it focusable/button-like.
    // Preserve original content by not wrapping; just styling.
    titleEl.classList.add(_config__WEBPACK_IMPORTED_MODULE_0__.BLUR_CLASS);
    // If titleEl is not natively focusable, make it so
    if (!titleEl.hasAttribute("tabindex")) {
        titleEl.setAttribute("tabindex", "0");
    }
    titleEl.setAttribute("role", "button");
    titleEl.setAttribute("aria-pressed", "false");
    titleEl.setAttribute("aria-label", "Spoiler: click to reveal chapter title");
    titleEl.title = "Click to reveal chapter title";
    attachRevealListeners(titleEl);
    titleEl.setAttribute(_config__WEBPACK_IMPORTED_MODULE_0__.PROCESSED_MARKER, "true");
    (0,_logger__WEBPACK_IMPORTED_MODULE_1__.log)(`Blurred entire title (no <b>): ${titleEl.textContent?.trim().slice(0, 60) ?? ""}`);
    return true;
}
function processAllVisibleTitles() {
    if (!isNovelChapterPage()) {
        (0,_logger__WEBPACK_IMPORTED_MODULE_1__.log)("Skipped: not a novel chapter page");
        return;
    }
    const nodes = document.querySelectorAll(_config__WEBPACK_IMPORTED_MODULE_0__.TITLE_SELECTORS);
    if (nodes.length === 0) {
        return;
    }
    let wrapped = 0;
    const seen = new Set();
    nodes.forEach((el) => {
        if (seen.has(el)) {
            return;
        }
        seen.add(el);
        // Deduplicate: only process the outermost .text-2xl per chapter-container
        // If element is inside another already-processed title, skip.
        if (el.closest(`[${_config__WEBPACK_IMPORTED_MODULE_0__.PROCESSED_MARKER}]`) && el.hasAttribute(_config__WEBPACK_IMPORTED_MODULE_0__.PROCESSED_MARKER)) {
            return;
        }
        if (wrapTitleElement(el)) {
            wrapped++;
        }
    });
    if (wrapped > 0) {
        (0,_logger__WEBPACK_IMPORTED_MODULE_1__.logGroup)(`Blurred ${wrapped} chapter title(s)`);
        (0,_logger__WEBPACK_IMPORTED_MODULE_1__.log)(`${wrapped} title(s) blurred as spoiler`);
        (0,_logger__WEBPACK_IMPORTED_MODULE_1__.logGroupEnd)();
    }
}
function observeTitleMutations() {
    // Instant microtask scheduler — achieves the same immediate feel as
    // wtr-lab-uncensor / wtr-lab-term-replacer but without their 250-500 ms
    // debounce, so back/forward and SPA chapter switches never flash unblurred.
    let scheduled = false;
    const runNow = () => {
        if (isNovelChapterPage()) {
            processAllVisibleTitles();
        }
    };
    const scheduleImmediate = () => {
        if (scheduled) {
            return;
        }
        scheduled = true;
        const flush = () => {
            scheduled = false;
            runNow();
        };
        if (typeof queueMicrotask === "function") {
            queueMicrotask(flush);
        }
        else {
            Promise.resolve().then(flush);
        }
    };
    const scheduleWithRetry = () => {
        scheduleImmediate();
        setTimeout(scheduleImmediate, 50);
        setTimeout(scheduleImmediate, 250);
    };
    // Ensure pre-hide blur is present before any new chapter paints (covers bfcache/BFCache restores).
    ensureStylesInjected();
    const handleMutations = (mutationsList) => {
        for (const mutation of mutationsList) {
            if (mutation.type === "childList") {
                // Site often injects header title as a Text node after <b> (e.g. "#251" + "Briefing on Chapter 248…")
                // or as fragmented .text-patch spans. Those are Text-node addedNodes that the old
                // Element-only filter missed, leaving the header marked processed but never wrapped.
                const target = mutation.target;
                if (target instanceof Element) {
                    if (target.matches(_config__WEBPACK_IMPORTED_MODULE_0__.TITLE_SELECTORS) ||
                        target.closest(_config__WEBPACK_IMPORTED_MODULE_0__.TITLE_SELECTORS) ||
                        target.matches(_config__WEBPACK_IMPORTED_MODULE_0__.CONTENT_SELECTORS) ||
                        target.closest(_config__WEBPACK_IMPORTED_MODULE_0__.CONTENT_SELECTORS)) {
                        scheduleImmediate();
                        return;
                    }
                }
                else {
                    const parent = mutation.target.parentElement;
                    if (parent?.matches(_config__WEBPACK_IMPORTED_MODULE_0__.TITLE_SELECTORS) || parent?.closest(_config__WEBPACK_IMPORTED_MODULE_0__.TITLE_SELECTORS) || parent?.closest(_config__WEBPACK_IMPORTED_MODULE_0__.CONTENT_SELECTORS)) {
                        scheduleImmediate();
                        return;
                    }
                }
                for (const node of mutation.addedNodes) {
                    if (node.nodeType === Node.ELEMENT_NODE) {
                        const el = node;
                        if (el.matches(_config__WEBPACK_IMPORTED_MODULE_0__.CONTENT_SELECTORS) ||
                            el.querySelector(_config__WEBPACK_IMPORTED_MODULE_0__.CONTENT_SELECTORS) ||
                            el.matches(_config__WEBPACK_IMPORTED_MODULE_0__.TITLE_SELECTORS) ||
                            el.querySelector(_config__WEBPACK_IMPORTED_MODULE_0__.TITLE_SELECTORS) ||
                            el.closest(_config__WEBPACK_IMPORTED_MODULE_0__.TITLE_SELECTORS) ||
                            el.closest(_config__WEBPACK_IMPORTED_MODULE_0__.CONTENT_SELECTORS)) {
                            scheduleImmediate();
                            return;
                        }
                    }
                    else if (node.nodeType === Node.TEXT_NODE) {
                        const parent = node.parentElement;
                        if (parent?.matches(_config__WEBPACK_IMPORTED_MODULE_0__.TITLE_SELECTORS) || parent?.closest(_config__WEBPACK_IMPORTED_MODULE_0__.TITLE_SELECTORS) || parent?.closest(_config__WEBPACK_IMPORTED_MODULE_0__.CONTENT_SELECTORS)) {
                            scheduleImmediate();
                            return;
                        }
                    }
                }
                // For subtree re-renders where addedNodes is a larger container, the target check
                // above already fired. If not, fall through to no-op to avoid spamming on
                // unrelated DOM churn (term-replacer UI, etc.).
            }
            if (mutation.type === "characterData") {
                const parent = mutation.target.parentElement;
                if (parent?.closest(_config__WEBPACK_IMPORTED_MODULE_0__.TITLE_SELECTORS) || parent?.closest(_config__WEBPACK_IMPORTED_MODULE_0__.CONTENT_SELECTORS) || parent?.matches(_config__WEBPACK_IMPORTED_MODULE_0__.TITLE_SELECTORS)) {
                    scheduleImmediate();
                    return;
                }
            }
            if (mutation.type === "attributes") {
                const target = mutation.target;
                if (target instanceof Element) {
                    if (target.closest(_config__WEBPACK_IMPORTED_MODULE_0__.CONTENT_SELECTORS) ||
                        target.closest(_config__WEBPACK_IMPORTED_MODULE_0__.TITLE_SELECTORS) ||
                        target.matches?.(_config__WEBPACK_IMPORTED_MODULE_0__.TITLE_SELECTORS) ||
                        target.matches?.(_config__WEBPACK_IMPORTED_MODULE_0__.CONTENT_SELECTORS)) {
                        scheduleImmediate();
                        return;
                    }
                }
            }
        }
    };
    const startObserver = (root) => {
        const obs = new MutationObserver(handleMutations);
        obs.observe(root, {
            childList: true,
            subtree: true,
            characterData: true,
            attributes: true,
            attributeFilter: ["class"],
        });
        return obs;
    };
    let primaryObserver = null;
    const attachPrimary = () => {
        const root = document.body || document.documentElement;
        if (!root) {
            return;
        }
        if (primaryObserver) {
            primaryObserver.disconnect();
        }
        primaryObserver = startObserver(root);
    };
    if (document.body) {
        attachPrimary();
    }
    else {
        // At document-start body is null — watch documentElement until body exists, then re-anchor.
        const bodyWait = new MutationObserver(() => {
            if (document.body) {
                bodyWait.disconnect();
                attachPrimary();
                scheduleImmediate();
            }
        });
        bodyWait.observe(document.documentElement, { childList: true });
        document.addEventListener("DOMContentLoaded", () => {
            bodyWait.disconnect();
            attachPrimary();
            scheduleImmediate();
        }, { once: true });
        // Temporary observer on documentElement so early title inserts still fire.
        startObserver(document.documentElement);
    }
    const fireNav = () => {
        ensureStylesInjected();
        // WTR reuses the same header/wtr-line DOM nodes for the next chapter.
        // Drop stale markers/wrappers so the *new* title text is treated as fresh.
        resetTitleState();
        scheduleWithRetry();
    };
    window.addEventListener("popstate", fireNav);
    window.addEventListener("hashchange", fireNav);
    window.addEventListener("pageshow", fireNav);
    const origPush = history.pushState;
    const origReplace = history.replaceState;
    if (!history.pushState.__wtrTitleBlurPatched) {
        history.pushState = function (...args) {
            const ret = origPush.apply(this, args);
            fireNav();
            return ret;
        };
        history.pushState.__wtrTitleBlurPatched = true;
    }
    if (!history.replaceState.__wtrTitleBlurPatched) {
        history.replaceState = function (...args) {
            const ret = origReplace.apply(this, args);
            fireNav();
            return ret;
        };
        history.replaceState.__wtrTitleBlurPatched = true;
    }
    // Lightweight URL-change poll as safety net for routers that bypass history (e.g., Next.js shallow routing)
    let lastHref = location.href;
    setInterval(() => {
        if (location.href !== lastHref) {
            lastHref = location.href;
            fireNav();
        }
    }, 800);
}
function clearAllBlurs() {
    // Remove wrappers: unwrap .wtr-title-blur spans that are wrappers (have role button and are inside title)
    document.querySelectorAll(`.${_config__WEBPACK_IMPORTED_MODULE_0__.BLUR_CLASS}`).forEach((el) => {
        const wrapper = el;
        // If wrapper is the title itself (no parent title with <b>), just remove blur classes
        const parentTitle = wrapper.closest(_config__WEBPACK_IMPORTED_MODULE_0__.TITLE_SELECTORS);
        if (parentTitle && wrapper !== parentTitle) {
            // Unwrap: move children back to parent title, then remove wrapper
            const parent = wrapper.parentElement;
            if (parent) {
                while (wrapper.firstChild) {
                    parent.insertBefore(wrapper.firstChild, wrapper);
                }
                wrapper.remove();
            }
        }
        else {
            // Direct title element blur
            wrapper.classList.remove(_config__WEBPACK_IMPORTED_MODULE_0__.BLUR_CLASS, _config__WEBPACK_IMPORTED_MODULE_0__.REVEALED_CLASS);
            wrapper.removeAttribute("role");
            wrapper.removeAttribute("aria-pressed");
            wrapper.removeAttribute("aria-label");
            wrapper.removeAttribute("data-blur-listeners");
        }
    });
    // Clear processed markers so reprocess can happen
    document.querySelectorAll(`[${_config__WEBPACK_IMPORTED_MODULE_0__.PROCESSED_MARKER}]`).forEach((el) => {
        el.removeAttribute(_config__WEBPACK_IMPORTED_MODULE_0__.PROCESSED_MARKER);
    });
    // Remove style
    const style = document.getElementById(STYLE_ID);
    if (style) {
        style.remove();
    }
}
function reprocessAfterEnable() {
    clearAllBlurs();
    setTimeout(() => {
        ensureStylesInjected();
        processAllVisibleTitles();
    }, 80);
}
function ensureInitialStyles() {
    // Inject at document-start regardless of current URL — the CSS itself is scoped
    // to novel title selectors, so non-novel pages pay ~0 cost and SPA navigation
    // into a chapter is already blurred on first paint.
    ensureStylesInjected();
}


/***/ }

/******/ 	});
/************************************************************************/
/******/ 	// The module cache
/******/ 	const __webpack_module_cache__ = {};
/******/ 	
/******/ 	// The require function
/******/ 	function __webpack_require__(moduleId) {
/******/ 		// Check if module is in cache
/******/ 		const cachedModule = __webpack_module_cache__[moduleId];
/******/ 		if (cachedModule !== undefined) {
/******/ 			return cachedModule.exports;
/******/ 		}
/******/ 		// Create a new module (and put it into the cache)
/******/ 		const module = __webpack_module_cache__[moduleId] = {
/******/ 			// no module.id needed
/******/ 			// no module.loaded needed
/******/ 			exports: {}
/******/ 		};
/******/ 	
/******/ 		// Execute the module function
/******/ 		if (!(moduleId in __webpack_modules__)) {
/******/ 			delete __webpack_module_cache__[moduleId];
/******/ 			const e = new Error("Cannot find module '" + moduleId + "'");
/******/ 			e.code = 'MODULE_NOT_FOUND';
/******/ 			throw e;
/******/ 		}
/******/ 		__webpack_modules__[moduleId](module, module.exports, __webpack_require__);
/******/ 	
/******/ 		// Return the exports of the module
/******/ 		return module.exports;
/******/ 	}
/******/ 	
/************************************************************************/
/******/ 	/* webpack/runtime/define property getters */
/******/ 	// define getter/value functions for harmony exports
/******/ 	__webpack_require__.d = (exports, definition) => {
/******/ 		for(var key in definition) {
/******/ 			if(__webpack_require__.o(definition, key) && !__webpack_require__.o(exports, key)) {
/******/ 				Object.defineProperty(exports, key, { enumerable: true, get: definition[key] });
/******/ 			}
/******/ 		}
/******/ 	};
/******/ 	
/******/ 	/* webpack/runtime/hasOwnProperty shorthand */
/******/ 	__webpack_require__.o = (obj, prop) => (Object.prototype.hasOwnProperty.call(obj, prop));
/******/ 	
/******/ 	/* webpack/runtime/make namespace object */
/******/ 	// define __esModule on exports
/******/ 	__webpack_require__.r = (exports) => {
/******/ 		Object.defineProperty(exports, Symbol.toStringTag, { value: 'Module' });
/******/ 		Object.defineProperty(exports, '__esModule', { value: true });
/******/ 	};
/******/ 	
/************************************************************************/
let __webpack_exports__ = {};
// This entry needs to be wrapped in an IIFE because it needs to be isolated against other modules in the chunk.
(() => {
/*!**********************!*\
  !*** ./src/index.ts ***!
  \**********************/
__webpack_require__.r(__webpack_exports__);
/* harmony import */ var _modules_config__WEBPACK_IMPORTED_MODULE_0__ = __webpack_require__(/*! ./modules/config */ "./src/modules/config.ts");
/* harmony import */ var _modules_logger__WEBPACK_IMPORTED_MODULE_1__ = __webpack_require__(/*! ./modules/logger */ "./src/modules/logger.ts");
/* harmony import */ var _modules_titleBlur__WEBPACK_IMPORTED_MODULE_2__ = __webpack_require__(/*! ./modules/titleBlur */ "./src/modules/titleBlur.ts");
/**
 * WTR Lab Title Blur — entry point.
 *
 * Blurs chapter titles on wtr-lab.com as spoilers. Titles stay blurred by
 * default and are revealed on click/tap or keyboard activation (Enter/Space)
 * with full desktop and Android support. Strictly targets novel chapters and
 * stays compatible with other WTR Lab userscripts via isolated markers.
 */



const ENABLED_DEFAULT = true;
function isEnabled() {
    return GM_getValue(_modules_config__WEBPACK_IMPORTED_MODULE_0__.ENABLED_STORAGE_KEY, ENABLED_DEFAULT);
}
function toggleEnabled() {
    const next = !isEnabled();
    GM_setValue(_modules_config__WEBPACK_IMPORTED_MODULE_0__.ENABLED_STORAGE_KEY, next);
    if (next) {
        (0,_modules_titleBlur__WEBPACK_IMPORTED_MODULE_2__.reprocessAfterEnable)();
        alert("WTR Lab Title Blur: ENABLED — chapter titles will be blurred as spoilers.");
    }
    else {
        (0,_modules_titleBlur__WEBPACK_IMPORTED_MODULE_2__.clearAllBlurs)();
        alert("WTR Lab Title Blur: DISABLED — titles are now visible (reload to re-blur).");
    }
}
// Keep menu commands available everywhere for discoverability.
GM_registerMenuCommand("Toggle Title Blur", toggleEnabled);
GM_registerMenuCommand("Toggle Logging (Title Blur)", _modules_logger__WEBPACK_IMPORTED_MODULE_1__.toggleLogging);
if (isEnabled()) {
    // Inject at document-start so even the first paint of a title is blurred (pre-hide CSS).
    (0,_modules_titleBlur__WEBPACK_IMPORTED_MODULE_2__.ensureInitialStyles)();
    (0,_modules_titleBlur__WEBPACK_IMPORTED_MODULE_2__.observeTitleMutations)();
    const runImmediate = () => {
        if ((0,_modules_titleBlur__WEBPACK_IMPORTED_MODULE_2__.isNovelChapterPage)()) {
            (0,_modules_titleBlur__WEBPACK_IMPORTED_MODULE_2__.processAllVisibleTitles)();
        }
    };
    // Immediate + rAF + timed retries mirrors wtr-lab-uncensor/term-replacer smoothness
    // but without their 250-500 ms gaps — title never flashes on back/forward SPA nav.
    runImmediate();
    if (typeof queueMicrotask === "function") {
        queueMicrotask(runImmediate);
    }
    if (typeof requestAnimationFrame === "function") {
        requestAnimationFrame(runImmediate);
    }
    setTimeout(runImmediate, 50);
    setTimeout(runImmediate, 250);
}

})();

/******/ })()
;