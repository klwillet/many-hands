// Quick check that Firebase AI Logic (Gemini) answers for this project, using the model the app uses.
import { initializeApp } from 'firebase/app';
import { getAI, getGenerativeModel, GoogleAIBackend } from 'firebase/ai';
import { firebaseConfig } from '../../src/firebase.config.js';

const ai = getAI(initializeApp(firebaseConfig), { backend: new GoogleAIBackend() });
const model = getGenerativeModel(ai, { model: 'gemini-3.5-flash-lite' });
const r = await model.generateContent('Reply with exactly: AI search is working.');
console.log(r.response.text());
process.exit(0);
