(() => {
  const sdkUrl = 'https://www.gstatic.com/firebasejs/13.4.0';
  const loopback = ['localhost', '127.0.0.1', '[::1]'].includes(location.hostname);
  let sdkReady;

  async function loadFirebase({ firebase, appCheckSiteKey, appCheckDebug, cloudModel }) {
    const [appSdk, checkSdk, aiSdk] = await Promise.all([
      import(`${sdkUrl}/firebase-app.js`),
      import(`${sdkUrl}/firebase-app-check.js`),
      import(`${sdkUrl}/firebase-ai.js`),
    ]);
    const app = appSdk.initializeApp(firebase);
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
      ai: aiSdk.getAI(app, { backend: new aiSdk.GoogleAIBackend() }),
      aiSdk,
      cloudModel,
      appCheckConfigured: Boolean(appCheckSiteKey || useDebug),
    };
  }

  function prepare(configJson) {
    if (!sdkReady) {
      sdkReady = loadFirebase(JSON.parse(configJson));
      // Kaiwe can open a lesson even if the Firebase SDK cannot load.
      sdkReady.catch(() => {});
    }
  }

  async function generate(requestJson, onText) {
    const {
      prompt, allowCloud, studentRequest, expectsJson,
      assessmentSchema, maxOutputTokens, attachments,
    } = JSON.parse(requestJson);
    try {
      const { ai, aiSdk, cloudModel, appCheckConfigured } = await sdkReady;
      const { InferenceMode, getGenerativeModel } = aiSdk;
      if (allowCloud && !appCheckConfigured) {
        return JSON.stringify({ error: 'Set up Firebase App Check to use cloud inference.' });
      }
      const canRunLocally = attachments.length === 0;
      const generationConfig = {
        ...(expectsJson ? { responseMimeType: 'application/json' } : {}),
        ...(assessmentSchema ? { responseJsonSchema: assessmentSchema } : {}),
        ...(maxOutputTokens ? { maxOutputTokens } : {}),
      };
      const inCloudParams = { model: cloudModel, generationConfig };
      let mode = InferenceMode.ONLY_IN_CLOUD;
      if (!allowCloud) {
        mode = InferenceMode.ONLY_ON_DEVICE;
      } else if (studentRequest && canRunLocally) {
        mode = InferenceMode.PREFER_ON_DEVICE;
      }
      const model = getGenerativeModel(ai, {
        mode,
        ...(allowCloud ? { inCloudParams } : {}),
        ...(assessmentSchema && mode !== InferenceMode.ONLY_IN_CLOUD ? {
          onDeviceParams: { promptOptions: { responseConstraint: assessmentSchema } },
        } : {}),
      });

      if (mode !== InferenceMode.ONLY_IN_CLOUD) {
        const initialized = model.initializeDeviceModel();
        if (!allowCloud) {
          await initialized;
        } else {
          // The SDK can use cloud fallback while Chrome prepares its model.
          initialized.catch(() => {});
        }
      }

      const parts = [{ text: prompt }, ...attachments.map((inlineData) => ({ inlineData }))];
      const content = { contents: [{ role: 'user', parts }] };
      const response = onText ? await streamResponse(model, content, onText)
        : (await model.generateContent(content)).response;
      const requestedSource = {
        [InferenceMode.ONLY_IN_CLOUD]: 'in_cloud',
        [InferenceMode.ONLY_ON_DEVICE]: 'on_device',
      }[mode];
      return JSON.stringify({
        text: response.text(),
        inferenceSource: response.inferenceSource ?? requestedSource,
      });
    } catch (error) {
      console.warn('Kaiwe Firebase AI failed.', error.code ?? error.name);
      return JSON.stringify({
        error: allowCloud
          ? 'Firebase AI could not respond. Check your connection and App Check setup, then retry.'
          : 'The Chrome on-device model is unavailable. Prepare it in Chrome or allow cloud fallback in Settings.',
      });
    }
  }

  async function streamResponse(model, content, onText) {
    const { stream, response } = await model.generateContentStream(content);
    response.catch(() => {});
    for await (const chunk of stream) {
      const delta = chunk.text();
      if (delta) onText(delta);
    }
    return response;
  }

  window.kaiweFirebaseAI = { prepare, generate };
})();
