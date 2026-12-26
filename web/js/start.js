// Starts the page inside the game.
import { page } from './main.js';
import { Street } from './sound.js';
import { look } from '../look/look.js';

const resource = typeof GetParentResourceName === 'function' ? GetParentResourceName() : 'cdr_busking';
const post = (name, data) => fetch(`https://${resource}/${name}`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(data ?? {}) }).then((r) => r.json()).catch(() => null);
const sound = () => { const ctx = new AudioContext({ latencyHint: 'interactive' }); return { ctx, make: (time) => new Street(ctx, time) }; };

page({ post, view: look(), sound });
