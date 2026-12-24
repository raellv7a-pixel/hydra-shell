pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons

Singleton {
  id: root

  property bool fetching: false
  property var currentResults: []
  property string lastError: ""
  property string currentQuery: ""
  property int currentPage: 1
  property var activeSearchProcess: null
  property var inFlightDownloads: ({})

  readonly property int pageSize: 24
  readonly property string baseUrl: "https://moewalls.com"
  readonly property string userAgent: "Mozilla/5.0"

  signal searchCompleted(var results)
  signal searchFailed(string error)
  signal videoDownloaded(string videoId, string localPath)
  signal videoDownloadFailed(string videoId, string error)

  readonly property string searchScript: ['set -o pipefail; ', 'query="$1"; page="${2:-1}"; ', 'url="https://moewalls.com/wp-json/wp/v2/posts?per_page=24&page=${page}&_embed=1"; ', 'if [ -n "$query" ]; then q=$(printf "%s" "$query" | jq -sRr @uri); ', 'url="${url}&search=${q}"; fi; ', 'curl -fsSL --max-time 45 -A "Mozilla/5.0" "$url" 2>/dev/null | jq -c \'.[]? | (._embedded["wp:featuredmedia"][0].source_url // "") as $thumb | ($thumb | sub("/uploads/(?<y>[0-9]{4})/[0-9]{2}/(?<b>[^/]+)-thumb\\\\.(jpe?g|png)"; "/uploads/preview/\\(.y)/\\(.b)-preview.webm")) as $vid | {id: (.id|tostring), thumb: $thumb, video: $vid, dl: $vid, name: (.title.rendered | gsub(" Live Wallpaper$"; ""))}\' 2>/dev/null'].join("")

  Component {
    id: searchProcessComponent

    Process {
      id: searchProcess

      property string requestQuery: ""
      property int requestPage: 1

      stdout: StdioCollector {}
      stderr: StdioCollector {}

      onExited: exitCode => root._handleSearchExit(searchProcess, exitCode)
    }
  }

  Component {
    id: downloadProcessComponent

    Process {
      id: downloadProcess

      property string videoId: ""
      property string url: ""
      property string fallbackUrl: ""
      property string destinationDirectory: ""
      property string finalPath: ""
      property string temporaryPath: ""
      property string stage: "mkdir"
      property var callbacks: []

      command: {
        switch (stage) {
          case "mkdir":
            return ["mkdir", "-p", "--", destinationDirectory];
          case "download":
            return ["curl", "--fail", "--location", "--silent", "--show-error", "--retry", "2", "--retry-delay", "1", "--connect-timeout", "15", "--max-time", "300", "--user-agent", root.userAgent, "--referer", root.baseUrl + "/", "--output", temporaryPath, url];
          case "validate":
            return ["file", "--brief", "--mime-type", "--", temporaryPath];
          case "commit":
            return ["mv", "--force", "--", temporaryPath, finalPath];
          default:
            return [];
        }
      }

      stdout: StdioCollector {}
      stderr: StdioCollector {}

      onExited: exitCode => root._handleDownloadStage(downloadProcess, exitCode)
    }
  }

  function search(query, page) {
    const normalizedQuery = String(query || "").trim();
    const normalizedPage = Math.max(1, Number(page) || 1);

    if (activeSearchProcess) {
      const obsoleteProcess = activeSearchProcess;
      activeSearchProcess = null;
      obsoleteProcess.running = false;
      _destroyProcessLater(obsoleteProcess);
    }

    currentQuery = normalizedQuery;
    currentPage = normalizedPage;
    lastError = "";
    fetching = true;

    const process = searchProcessComponent.createObject(root, {
                                                          requestQuery: normalizedQuery,
                                                          requestPage: normalizedPage,
                                                          command: ["bash", "-c", searchScript, "_", normalizedQuery, String(normalizedPage)]
                                                        });
    if (!process) {
      _publishSearchFailure(I18n.tr("common.error"));
      return;
    }

    activeSearchProcess = process;
    process.running = true;
  }

  function _handleSearchExit(process, exitCode) {
    if (!process || process !== activeSearchProcess) {
      if (process) {
        _destroyProcessLater(process);
      }
      return;
    }

    activeSearchProcess = null;
    fetching = false;
    const output = process.stdout.text || "";
    const error = process.stderr.text.trim();
    _destroyProcessLater(process);

    if (exitCode !== 0) {
      if (error !== "") {
        Logger.e("MoeWalls", "Search failed:", error);
      }
      _publishSearchFailure(error !== "" ? error : I18n.tr("common.error"));
      return;
    }

    const results = [];
    const lines = output.split("\n");
    for (let index = 0; index < lines.length; index++) {
      const line = lines[index].trim();
      if (line === "") {
        continue;
      }
      try {
        const item = JSON.parse(line);
        if (item && item.id && item.thumb) {
          item.name = String(item.name || "").trim() || ("MoeWalls " + item.id);
          item.resolution = "";
          results.push(item);
        }
      } catch (parseError) {
        Logger.w("MoeWalls", "Skipping malformed result line:", parseError);
      }
    }

    currentResults = results;
    lastError = "";
    searchCompleted(results);
  }

  function _publishSearchFailure(error) {
    fetching = false;
    lastError = error;
    currentResults = [];
    searchFailed(error);
  }

  function downloadVideo(item, callback) {
    const id = item && item.id ? String(item.id).replace(/[^0-9]/g, "") : "";
    const primaryUrl = item && item.dl ? String(item.dl) : (item && item.video ? String(item.video) : "");
    const videoUrl = item && item.video ? String(item.video) : "";
    const url = primaryUrl.startsWith(baseUrl + "/") ? primaryUrl : (videoUrl.startsWith(baseUrl + "/") ? videoUrl : "");
    if (id === "" || url === "") {
      const error = I18n.tr("wallpaper.live-video.download-failed");
      videoDownloadFailed(id, error);
      if (callback) {
        callback("", error);
      }
      return;
    }
    const fallbackUrl = (videoUrl.startsWith(baseUrl + "/") && videoUrl !== url) ? videoUrl : "";

    const destinationDirectory = Quickshell.env("HOME") + "/Pictures/livewalls";
    const finalPath = destinationDirectory + "/moewalls-" + id + ".webm";
    const existing = _findInFlightById(id);
    if (existing) {
      if (callback) {
        existing.callbacks.push(callback);
      }
      return;
    }

    const process = downloadProcessComponent.createObject(root, {
                                                            videoId: id,
                                                            url: url,
                                                            fallbackUrl: fallbackUrl,
                                                            destinationDirectory: destinationDirectory,
                                                            finalPath: finalPath,
                                                            temporaryPath: finalPath + ".part-" + Date.now(),
                                                            callbacks: callback ? [callback] : []
                                                          });
    if (!process) {
      const error = I18n.tr("wallpaper.live-video.download-failed");
      videoDownloadFailed(id, error);
      if (callback) {
        callback("", error);
      }
      return;
    }

    inFlightDownloads[finalPath] = process;
    process.running = true;
  }

  function _findInFlightById(id) {
    const keys = Object.keys(inFlightDownloads);
    for (let index = 0; index < keys.length; index++) {
      const process = inFlightDownloads[keys[index]];
      if (process && process.videoId === id) {
        return process;
      }
    }
    return null;
  }

  function _retryWithFallback(process) {
    if (!process || !process.fallbackUrl) {
      return false;
    }
    Logger.w("MoeWalls", "Falling back to secondary URL for", process.videoId);
    process.url = process.fallbackUrl;
    process.fallbackUrl = "";
    if (process.temporaryPath) {
      Quickshell.execDetached(["rm", "-f", "--", process.temporaryPath]);
    }
    _runDownloadStage(process, "download");
    return true;
  }

  function _extensionForMime(mime) {
    switch (mime) {
    case "video/webm":
      return "webm";
    case "video/mp4":
      return "mp4";
    case "video/ogg":
      return "ogv";
    case "video/quicktime":
      return "mov";
    default:
      return "";
    }
  }

  function _handleDownloadStage(process, exitCode) {
    if (!process) {
      return;
    }
    if (exitCode !== 0) {
      const detail = process.stderr && process.stderr.text ? process.stderr.text.trim() : "";
      if (detail !== "") {
        Logger.e("MoeWalls", "Download failed:", detail);
      }
      if (process.stage === "download" && _retryWithFallback(process)) {
        return;
      }
      _finishDownload(process, false, I18n.tr("wallpaper.live-video.download-failed"));
      return;
    }

    if (process.stage === "mkdir") {
      _runDownloadStage(process, "download");
    } else if (process.stage === "download") {
      _runDownloadStage(process, "validate");
    } else if (process.stage === "validate") {
      const mimeType = (process.stdout && process.stdout.text ? process.stdout.text : "").trim().toLowerCase();
      const extension = _extensionForMime(mimeType);
      if (extension === "") {
        if (_retryWithFallback(process)) {
          return;
        }
        _finishDownload(process, false, I18n.tr("wallpaper.live-video.download-failed"));
        return;
      }
      const directory = process.finalPath.substring(0, process.finalPath.lastIndexOf("/"));
      const desiredPath = directory + "/moewalls-" + process.videoId + "." + extension;
      if (desiredPath !== process.finalPath) {
        delete inFlightDownloads[process.finalPath];
        process.finalPath = desiredPath;
        inFlightDownloads[desiredPath] = process;
      }
      _runDownloadStage(process, "commit");
    } else if (process.stage === "commit") {
      _finishDownload(process, true, "");
    }
  }

  function _runDownloadStage(process, stage) {
    process.stage = stage;
    Qt.callLater(() => {
      if (process) {
        process.running = true;
      }
    });
  }

  function _finishDownload(process, success, error) {
    const callbacks = process.callbacks ? process.callbacks.slice() : [];
    const id = process.videoId;
    const finalPath = process.finalPath;
    const temporaryPath = process.temporaryPath;
    process.callbacks = [];
    delete inFlightDownloads[finalPath];

    if (!success) {
      Quickshell.execDetached(["rm", "-f", "--", temporaryPath]);
    }

    // Leave the Process.onExited stack before destroying the dynamic object.
    Qt.callLater(() => {
      if (process) {
        process.destroy();
      }
      Qt.callLater(() => {
        if (success) {
          videoDownloaded(id, finalPath);
        } else {
          videoDownloadFailed(id, error);
        }

        for (let index = 0; index < callbacks.length; index++) {
          try {
            callbacks[index](success ? finalPath : "", success ? "" : error);
          } catch (callbackError) {
            Logger.e("MoeWalls", "Download callback failed:", callbackError);
          }
        }
      });
    });
  }

  function _destroyProcessLater(process) {
    Qt.callLater(() => {
      if (process) {
        process.destroy();
      }
    });
  }
}
