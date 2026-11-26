// ---
// title: frontend/src/components/providers
// description: '클라이언트 Providers — 마운트될 때 QueryClient(createQueryClient) 하나를 useState 로 한 번만 만들어 QueryClientProvider 로 감싼다'
// authors: [coralstay]
// license: AGPL-3.0-only
// status: draft
// created_date: '2026-11-06'
// updated_date: '2026-11-06'
// ---
"use client";

import { QueryClientProvider } from "@tanstack/react-query";
import { useState, type ReactNode } from "react";

import { createQueryClient } from "@/lib/query";

export function Providers({ children }: { children: ReactNode }) {
  const [client] = useState(createQueryClient);
  return <QueryClientProvider client={client}>{children}</QueryClientProvider>;
}
