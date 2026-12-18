export interface Env {
  DB: D1Database;
  HUB: DurableObjectNamespace;
  ASSETS: Fetcher;
  FIBER_MODE: 'mock' | 'live';
  FIBER_CURRENCY: string;
  FIBER_BUYER_RPC?: string;
  FIBER_VENDOR_RPC?: string;
  FIBER_RIDER_RPC?: string;
  FIBER_RPC_TOKEN?: string;
  NGN_PER_CKB: string;
  HOLD_SECONDS: string;
  APP_URL: string;
}

export type Role = 'buyer' | 'vendor' | 'rider';

export interface User {
  id: string;
  name: string;
  phone: string;
  role: Role;
  created_at: number;
}

export type OrderStatus = 'draft' | 'awaiting_payment' | 'locked' | 'paid' | 'refunded' | 'expired' | 'failed';
