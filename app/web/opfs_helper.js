(() => {
  const storageRoot = async () => {
    if (!navigator.storage?.getDirectory) {
      throw new Error('This browser does not support private model storage.');
    }
    return navigator.storage.getDirectory();
  };

  const removePartial = async (filename) => {
    try {
      const root = await storageRoot();
      await root.removeEntry(filename);
    } catch (_) {
      // The partial file may not have been created yet.
    }
  };

  window.flutterGemmaOPFS = {
    async isModelCached(filename) {
      try {
        const root = await storageRoot();
        await root.getFileHandle(filename);
        return true;
      } catch (_) {
        return false;
      }
    },

    async getCachedModelSize(filename) {
      try {
        const root = await storageRoot();
        const handle = await root.getFileHandle(filename);
        return (await handle.getFile()).size;
      } catch (_) {
        return null;
      }
    },

    async downloadToOPFS(url, filename, authToken, onProgress, abortSignal) {
      const options = {};
      if (authToken) options.headers = { Authorization: `Bearer ${authToken}` };
      if (abortSignal) options.signal = abortSignal;

      let reader;
      let writer;
      try {
        const response = await fetch(url, options);
        if (!response.ok) {
          throw new Error(`Model download failed with HTTP ${response.status}.`);
        }
        if (!response.body) {
          throw new Error('The model server returned an empty response body.');
        }

        const total = Number(response.headers.get('content-length')) || 0;
        const estimate = await navigator.storage.estimate();
        const available = (estimate.quota || 0) - (estimate.usage || 0);
        if (total > 0 && available > 0 && total > available) {
          throw new Error('There is not enough browser storage for this model.');
        }

        const root = await storageRoot();
        const handle = await root.getFileHandle(filename, { create: true });
        writer = await handle.createWritable();
        reader = response.body.getReader();
        let received = 0;
        let lastProgress = -1;

        while (true) {
          if (abortSignal?.aborted) throw new DOMException('Aborted', 'AbortError');
          const chunk = await reader.read();
          if (chunk.done) break;
          await writer.write(chunk.value);
          received += chunk.value.byteLength;
          if (total > 0) {
            const progress = Math.min(100, Math.round((received / total) * 100));
            if (progress !== lastProgress) {
              lastProgress = progress;
              onProgress(progress);
            }
          }
        }

        await writer.close();
        writer = null;
        onProgress(100);
        return true;
      } catch (error) {
        try {
          await reader?.cancel();
        } catch (_) {
          // Ignore cleanup errors and preserve the original failure.
        }
        try {
          await writer?.abort();
        } catch (_) {
          // Ignore cleanup errors and preserve the original failure.
        }
        await removePartial(filename);
        throw error;
      }
    },

    async getStreamReader(filename) {
      return (await this.getReadableStream(filename)).getReader();
    },

    async getReadableStream(filename) {
      const root = await storageRoot();
      const handle = await root.getFileHandle(filename);
      return (await handle.getFile()).stream();
    },

    async deleteModel(filename) {
      const root = await storageRoot();
      await root.removeEntry(filename);
    },

    async getStorageStats() {
      const estimate = await navigator.storage.estimate();
      return { usage: estimate.usage || 0, quota: estimate.quota || 0 };
    },

    async clearAll() {
      const root = await storageRoot();
      let removed = 0;
      for await (const [name, handle] of root.entries()) {
        if (handle.kind !== 'file') continue;
        await root.removeEntry(name);
        removed += 1;
      }
      return removed;
    },
  };
})();
