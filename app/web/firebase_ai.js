(() => {
  const sdkUrl = 'https://www.gstatic.com/firebasejs/13.4.0';
  const loopback = ['localhost', '127.0.0.1', '[::1]'].includes(location.hostname);
  const activeRequests = new Map();
  let config;
  let sdkReady;

  async function loadFirebase() {
    const {
      firebase, appCheckSiteKey, appCheckDebug, cloudModel, cloudLocation,
    } = config;
    const [appSdk, checkSdk, aiSdk] = await Promise.all([
      import(`${sdkUrl}/firebase-app.js`),
      import(`${sdkUrl}/firebase-app-check.js`),
      import(`${sdkUrl}/firebase-ai.js`),
    ]);
    const app = appSdk.getApps().find(({ name }) => name === '[DEFAULT]')
      ?? appSdk.initializeApp(firebase);
    const useDebug = appCheckDebug && loopback;
    if (useDebug) {
      self.FIREBASE_APPCHECK_DEBUG_TOKEN ??= true;
    }
    if (appCheckSiteKey || useDebug) {
      checkSdk.initializeAppCheck(app, {
        provider: new checkSdk.ReCaptchaEnterpriseProvider(appCheckSiteKey || 'debug'),
        isTokenAutoRefreshEnabled: true,
      });
    }

    return {
      ai: aiSdk.getAI(app, { backend: new aiSdk.AgentPlatformBackend(cloudLocation) }),
      aiSdk,
      cloudModel,
      appCheckConfigured: Boolean(appCheckSiteKey || useDebug),
    };
  }

  function ready() {
    sdkReady ??= loadFirebase().catch((error) => {
      sdkReady = undefined;
      throw error;
    });
    return sdkReady;
  }

  function prepare(configJson) {
    config = JSON.parse(configJson);
    // The app can open saved courses even when the SDK fails to load.
    ready().catch(() => {});
  }

  async function deviceStatus() {
    if (!self.LanguageModel?.availability) return 'unsupported';
    try {
      return await self.LanguageModel.availability();
    } catch {
      return 'unavailable';
    }
  }

  async function generate(requestJson, onText) {
    const {
      id, prompt, allowCloud, preferOnDevice, expectsJson,
      responseSchema, maxOutputTokens, attachments,
    } = JSON.parse(requestJson);
    const job = new AbortController();
    const { signal } = job;
    activeRequests.set(id, job);
    try {
      const { ai, aiSdk, cloudModel, appCheckConfigured } = await ready();
      if (signal.aborted) return JSON.stringify({});
      const { InferenceMode, getGenerativeModel } = aiSdk;
      const cloudReady = allowCloud && appCheckConfigured;
      if (!preferOnDevice && !cloudReady) {
        return JSON.stringify({ error: 'Set up Firebase App Check to use cloud inference.' });
      }
      const generationConfig = {
        ...(expectsJson ? { responseMimeType: 'application/json' } : {}),
        ...(responseSchema ? { responseJsonSchema: responseSchema } : {}),
        ...(maxOutputTokens ? { maxOutputTokens } : {}),
      };
      const inCloudParams = { model: cloudModel, generationConfig };
      let mode = InferenceMode.ONLY_IN_CLOUD;
      if (preferOnDevice) {
        mode = cloudReady ? InferenceMode.PREFER_ON_DEVICE : InferenceMode.ONLY_ON_DEVICE;
      }
      const localSignal = AbortSignal.any([signal, AbortSignal.timeout(30000)]);
      const model = getGenerativeModel(ai, {
        mode,
        ...(cloudReady ? { inCloudParams } : {}),
        ...(preferOnDevice ? {
          onDeviceParams: {
            createOptions: { signal },
            promptOptions: {
              signal: cloudReady ? localSignal : signal,
              ...(responseSchema ? { responseConstraint: responseSchema } : {}),
            },
          },
        } : {}),
      });

      if (preferOnDevice) {
        const initialized = model.initializeDeviceModel();
        if (cloudReady) {
          initialized.catch(() => {});
        } else {
          await initialized;
        }
      }
      if (signal.aborted) return JSON.stringify({});

      const parts = [{ text: prompt }, ...attachments.map((inlineData) => ({ inlineData }))];
      const content = { contents: [{ role: 'user', parts }] };
      const requestedSource = {
        [InferenceMode.ONLY_IN_CLOUD]: 'in_cloud',
        [InferenceMode.ONLY_ON_DEVICE]: 'on_device',
      }[mode];
      let lastSource;
      const notify = (delta, source) => {
        lastSource = source;
        onText(delta, source);
      };
      let response;
      let finalSource = requestedSource;
      try {
        response = onText
          ? await streamResponse(model, content, notify, signal, requestedSource)
          : (await model.generateContent(content, { signal })).response;
      } catch (error) {
        // The SDK falls back when the local model is unavailable. Chrome
        // exceptions from an attempted run need an explicit cloud retry.
        if (mode !== InferenceMode.PREFER_ON_DEVICE || signal.aborted || lastSource === 'in_cloud'
          || error instanceof aiSdk.AIError
          || (error.name === 'AbortError' && !localSignal.aborted)) throw error;
        const cloud = getGenerativeModel(ai, { mode: InferenceMode.ONLY_IN_CLOUD, inCloudParams });
        finalSource = 'in_cloud';
        if (onText && lastSource === 'on_device') onText('', finalSource);
        response = onText
          ? await streamResponse(cloud, content, notify, signal, finalSource)
          : (await cloud.generateContent(content, { signal })).response;
      }
      if (signal.aborted) return JSON.stringify({});

      return JSON.stringify({
        text: response.text(),
        inferenceSource: response.inferenceSource ?? finalSource,
      });
    } catch {
      return JSON.stringify({
        error: allowCloud
          ? 'Firebase AI could not respond. Check your connection and App Check setup, then try again.'
          : 'The Chrome on-device model is unavailable. Try again once it is ready or allow cloud fallback in Settings.',
      });
    } finally {
      activeRequests.delete(id);
    }
  }

  async function streamResponse(model, content, onText, signal, requestedSource) {
    const { stream, response } = await model.generateContentStream(content, { signal });
    response.catch(() => {});
    for await (const chunk of stream) {
      if (signal.aborted) return undefined;
      const delta = chunk.text();
      const source = chunk.inferenceSource?.toLowerCase() ?? requestedSource;
      if (delta && source) onText(delta, source);
    }
    return response;
  }

  function cancel(id) {
    activeRequests.get(id)?.abort();
  }

  window.kaiweFirebaseAI = { prepare, generate, deviceStatus, cancel };
})();
