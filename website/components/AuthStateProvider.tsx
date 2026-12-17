"use client";
import { createContext, useContext } from "react";

const AuthStateContext = createContext(false);
const SessionContext = createContext({authenticated:false, owner:null as string | null, demo:false});
export function AuthStateProvider({authenticated, owner, demo, children}: {
  authenticated: boolean; owner: string | null; demo: boolean; children: React.ReactNode;
}) {
  return <AuthStateContext.Provider value={authenticated}><SessionContext.Provider value={{authenticated, owner, demo}}>{children}</SessionContext.Provider></AuthStateContext.Provider>;
}
export function useAuthenticated() { return useContext(AuthStateContext); }
export function useCustomerSession() { return useContext(SessionContext); }
