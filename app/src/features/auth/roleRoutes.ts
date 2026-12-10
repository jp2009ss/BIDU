import type {SessionRole} from './validation';
export const demoHome=(role:SessionRole)=>({tutor:'/tutor',caregiver:'/cuidador',admin:'/admin'} as const)[role];
