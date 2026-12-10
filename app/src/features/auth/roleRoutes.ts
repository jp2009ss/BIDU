import type {DemoRole} from './validation';
export const demoHome=(role:DemoRole)=>({tutor:'/tutor',caregiver:'/cuidador'} as const)[role];
