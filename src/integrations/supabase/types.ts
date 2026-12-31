export type Json = string | number | boolean | null | { [key: string]: Json | undefined } | Json[];

export type Database = {
  // Allows to automatically instantiate createClient with right options
  // instead of createClient<Database, { PostgrestVersion: 'XX' }>(URL, KEY)
  __InternalSupabase: {
    PostgrestVersion: "14.15";
  };
  public: {
    Tables: {
      announcements: {
        Row: {
          body: string;
          created_at: string;
          created_by: string | null;
          id: string;
          title: string;
        };
        Insert: {
          body: string;
          created_at?: string;
          created_by?: string | null;
          id?: string;
          title: string;
        };
        Update: {
          body?: string;
          created_at?: string;
          created_by?: string | null;
          id?: string;
          title?: string;
        };
        Relationships: [
          {
            foreignKeyName: "announcements_created_by_fkey";
            columns: ["created_by"];
            isOneToOne: false;
            referencedRelation: "profiles";
            referencedColumns: ["id"];
          },
        ];
      };
      double_days: {
        Row: {
          created_at: string;
          day: string;
          id: string;
          multiplier: number;
        };
        Insert: {
          created_at?: string;
          day: string;
          id?: string;
          multiplier?: number;
        };
        Update: {
          created_at?: string;
          day?: string;
          id?: string;
          multiplier?: number;
        };
        Relationships: [];
      };
      finds: {
        Row: {
          city: string | null;
          continent: string | null;
          country: string | null;
          found_at: string;
          id: string;
          lat: number | null;
          lng: number | null;
          photo: string;
          points_awarded: number;
          region: string | null;
          rock_id: string;
          user_id: string;
        };
        Insert: {
          city?: string | null;
          continent?: string | null;
          country?: string | null;
          found_at?: string;
          id?: string;
          lat?: number | null;
          lng?: number | null;
          photo: string;
          points_awarded?: number;
          region?: string | null;
          rock_id: string;
          user_id?: string;
        };
        Update: {
          city?: string | null;
          continent?: string | null;
          country?: string | null;
          found_at?: string;
          id?: string;
          lat?: number | null;
          lng?: number | null;
          photo?: string;
          points_awarded?: number;
          region?: string | null;
          rock_id?: string;
          user_id?: string;
        };
        Relationships: [
          {
            foreignKeyName: "finds_rock_id_fkey";
            columns: ["rock_id"];
            isOneToOne: false;
            referencedRelation: "rocks";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "finds_user_id_fkey";
            columns: ["user_id"];
            isOneToOne: false;
            referencedRelation: "profiles";
            referencedColumns: ["id"];
          },
        ];
      };
      friendships: {
        Row: {
          created_at: string;
          friend_id: string;
          id: string;
          status: string;
          user_id: string;
        };
        Insert: {
          created_at?: string;
          friend_id: string;
          id?: string;
          status?: string;
          user_id?: string;
        };
        Update: {
          created_at?: string;
          friend_id?: string;
          id?: string;
          status?: string;
          user_id?: string;
        };
        Relationships: [
          {
            foreignKeyName: "friendships_friend_id_fkey";
            columns: ["friend_id"];
            isOneToOne: false;
            referencedRelation: "profiles";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "friendships_user_id_fkey";
            columns: ["user_id"];
            isOneToOne: false;
            referencedRelation: "profiles";
            referencedColumns: ["id"];
          },
        ];
      };
      messages: {
        Row: {
          body: string;
          created_at: string;
          id: string;
          recipient_id: string;
          sender_id: string;
        };
        Insert: {
          body: string;
          created_at?: string;
          id?: string;
          recipient_id: string;
          sender_id?: string;
        };
        Update: {
          body?: string;
          created_at?: string;
          id?: string;
          recipient_id?: string;
          sender_id?: string;
        };
        Relationships: [
          {
            foreignKeyName: "messages_recipient_id_fkey";
            columns: ["recipient_id"];
            isOneToOne: false;
            referencedRelation: "profiles";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "messages_sender_id_fkey";
            columns: ["sender_id"];
            isOneToOne: false;
            referencedRelation: "profiles";
            referencedColumns: ["id"];
          },
        ];
      };
      coop_missions: {
        Row: {
          accepted_at: string | null;
          completed_at: string | null;
          created_at: string;
          creator_bonus: number | null;
          creator_found_at: string | null;
          creator_id: string;
          expires_at: string;
          id: string;
          partner_bonus: number | null;
          partner_found_at: string | null;
          partner_id: string;
          rock_id: string;
          status: string;
        };
        Insert: {
          accepted_at?: string | null;
          completed_at?: string | null;
          created_at?: string;
          creator_bonus?: number | null;
          creator_found_at?: string | null;
          creator_id: string;
          expires_at: string;
          id?: string;
          partner_bonus?: number | null;
          partner_found_at?: string | null;
          partner_id: string;
          rock_id: string;
          status?: string;
        };
        Update: {
          accepted_at?: string | null;
          completed_at?: string | null;
          created_at?: string;
          creator_bonus?: number | null;
          creator_found_at?: string | null;
          creator_id?: string;
          expires_at?: string;
          id?: string;
          partner_bonus?: number | null;
          partner_found_at?: string | null;
          partner_id?: string;
          rock_id?: string;
          status?: string;
        };
        Relationships: [];
      };
      points_ledger: {
        Row: {
          amount: number;
          created_at: string;
          id: string;
          reason: string;
          ref: string;
          user_id: string;
        };
        Insert: {
          amount: number;
          created_at?: string;
          id?: string;
          reason: string;
          ref: string;
          user_id: string;
        };
        Update: {
          amount?: number;
          created_at?: string;
          id?: string;
          reason?: string;
          ref?: string;
          user_id?: string;
        };
        Relationships: [];
      };
      purchases: {
        Row: {
          created_at: string;
          item_id: string;
          price: number;
          seen: boolean;
          source: string;
          user_id: string;
        };
        Insert: {
          created_at?: string;
          item_id: string;
          price: number;
          seen?: boolean;
          source?: string;
          user_id: string;
        };
        Update: {
          created_at?: string;
          item_id?: string;
          price?: number;
          seen?: boolean;
          source?: string;
          user_id?: string;
        };
        Relationships: [];
      };
      rock_reports: {
        Row: {
          created_at: string;
          id: string;
          photo: string;
          resolution: string | null;
          resolved_at: string | null;
          rock_id: string;
          user_id: string;
        };
        Insert: {
          created_at?: string;
          id?: string;
          photo: string;
          resolution?: string | null;
          resolved_at?: string | null;
          rock_id: string;
          user_id: string;
        };
        Update: {
          created_at?: string;
          id?: string;
          photo?: string;
          resolution?: string | null;
          resolved_at?: string | null;
          rock_id?: string;
          user_id?: string;
        };
        Relationships: [];
      };
      admin_notifications: {
        Row: {
          created_at: string;
          id: string;
          kind: string;
          read_at: string | null;
          rock_id: string | null;
        };
        Insert: {
          created_at?: string;
          id?: string;
          kind: string;
          read_at?: string | null;
          rock_id?: string | null;
        };
        Update: {
          created_at?: string;
          id?: string;
          kind?: string;
          read_at?: string | null;
          rock_id?: string | null;
        };
        Relationships: [];
      };
      gangs: {
        Row: {
          boost_until: string | null;
          created_at: string;
          created_by: string | null;
          description: string;
          emblem: string;
          id: string;
          name: string;
        };
        Insert: { id?: string; name: string; description?: string; emblem?: string };
        Update: { name?: string; description?: string; emblem?: string };
        Relationships: [];
      };
      gang_members: {
        Row: { gang_id: string; joined_at: string; role: string; user_id: string };
        Insert: { gang_id: string; user_id: string; role?: string };
        Update: { role?: string };
        Relationships: [];
      };
      gang_messages: {
        Row: { body: string; created_at: string; gang_id: string; id: string; sender_id: string };
        Insert: { body: string; gang_id: string; id?: string; sender_id?: string };
        Update: { body?: string };
        Relationships: [];
      };
      find_photos: {
        Row: { find_id: string; photo: string; user_id: string };
        Insert: { find_id: string; photo: string; user_id: string };
        Update: { find_id?: string; photo?: string; user_id?: string };
        Relationships: [];
      };
      consents: {
        Row: {
          accepted_at: string;
          age_14_declared: boolean;
          terms_version: string;
          user_id: string;
        };
        Insert: {
          accepted_at?: string;
          age_14_declared: boolean;
          terms_version: string;
          user_id: string;
        };
        Update: {
          accepted_at?: string;
          age_14_declared?: boolean;
          terms_version?: string;
          user_id?: string;
        };
        Relationships: [];
      };
      shop_items: {
        Row: {
          active: boolean;
          created_at: string;
          description: string;
          ends_at: string | null;
          icon: string;
          id: string;
          kind: string;
          label: string;
          price: number | null;
          sort: number;
          starts_at: string | null;
          style: string;
          unlock: Json | null;
        };
        Insert: {
          active?: boolean;
          created_at?: string;
          description?: string;
          ends_at?: string | null;
          icon?: string;
          id: string;
          kind?: string;
          label: string;
          price?: number | null;
          sort?: number;
          starts_at?: string | null;
          style?: string;
          unlock?: Json | null;
        };
        Update: {
          active?: boolean;
          created_at?: string;
          description?: string;
          ends_at?: string | null;
          icon?: string;
          id?: string;
          kind?: string;
          label?: string;
          price?: number | null;
          sort?: number;
          starts_at?: string | null;
          style?: string;
          unlock?: Json | null;
        };
        Relationships: [];
      };
      player_locations: {
        Row: {
          lat: number;
          lng: number;
          updated_at: string;
          user_id: string;
        };
        Insert: {
          lat: number;
          lng: number;
          updated_at?: string;
          user_id?: string;
        };
        Update: {
          lat?: number;
          lng?: number;
          updated_at?: string;
          user_id?: string;
        };
        Relationships: [];
      };
      profiles: {
        Row: {
          avatar_url: string | null;
          banned: boolean;
          bio: string;
          created_at: string;
          id: string;
          last_login_date: string | null;
          latitude: number | null;
          longitude: number | null;
          nickname: string;
          plate_id: string | null;
          points_adjust: number;
          streak_best: number;
          streak_current: number;
          updated_at: string | null;
        };
        Insert: {
          avatar_url?: string | null;
          banned?: boolean;
          bio?: string;
          created_at?: string;
          id: string;
          last_login_date?: string | null;
          latitude?: number | null;
          longitude?: number | null;
          nickname: string;
          points_adjust?: number;
          streak_best?: number;
          streak_current?: number;
          updated_at?: string | null;
        };
        Update: {
          avatar_url?: string | null;
          banned?: boolean;
          bio?: string;
          created_at?: string;
          id?: string;
          last_login_date?: string | null;
          latitude?: number | null;
          longitude?: number | null;
          nickname?: string;
          plate_id?: string | null;
          points_adjust?: number;
          streak_best?: number;
          streak_current?: number;
          updated_at?: string | null;
        };
        Relationships: [];
      };
      rock_ratings: {
        Row: {
          created_at: string;
          feedback: string | null;
          rock_id: string;
          sentiment: number | null;
          stars: number;
          user_id: string;
        };
        Insert: {
          created_at?: string;
          feedback?: string | null;
          rock_id: string;
          sentiment?: number | null;
          stars: number;
          user_id: string;
        };
        Update: {
          created_at?: string;
          feedback?: string | null;
          rock_id?: string;
          sentiment?: number | null;
          stars?: number;
          user_id?: string;
        };
        Relationships: [
          {
            foreignKeyName: "rock_ratings_rock_id_fkey";
            columns: ["rock_id"];
            isOneToOne: false;
            referencedRelation: "rocks";
            referencedColumns: ["id"];
          },
        ];
      };
      rocks: {
        Row: {
          ai_points: number | null;
          ai_reason: string | null;
          clue: string;
          created_at: string;
          creator_id: string;
          deleted_at: string | null;
          difficulty: string;
          hidden_by: string | null;
          id: string;
          lat: number;
          lng: number;
          lore: string | null;
          gang_id: string | null;
          move_count: number;
          name: string;
          photo: string;
          points: number;
          points_override: number | null;
          rating_avg: number | null;
          rating_count: number;
          sentiment_avg: number | null;
          updated_at: string;
        };
        Insert: {
          ai_points?: number | null;
          ai_reason?: string | null;
          clue: string;
          created_at?: string;
          creator_id?: string;
          deleted_at?: string | null;
          difficulty?: string;
          hidden_by?: string | null;
          id?: string;
          lat: number;
          lng: number;
          lore?: string | null;
          gang_id?: string | null;
          move_count?: number;
          name: string;
          photo: string;
          points?: number;
          points_override?: number | null;
          rating_avg?: number | null;
          rating_count?: number;
          sentiment_avg?: number | null;
          updated_at?: string;
        };
        Update: {
          ai_points?: number | null;
          ai_reason?: string | null;
          clue?: string;
          created_at?: string;
          creator_id?: string;
          deleted_at?: string | null;
          difficulty?: string;
          hidden_by?: string | null;
          id?: string;
          lat?: number;
          lng?: number;
          lore?: string | null;
          move_count?: number;
          name?: string;
          photo?: string;
          points?: number;
          points_override?: number | null;
          rating_avg?: number | null;
          rating_count?: number;
          sentiment_avg?: number | null;
          updated_at?: string;
        };
        Relationships: [
          {
            foreignKeyName: "rocks_creator_id_fkey";
            columns: ["creator_id"];
            isOneToOne: false;
            referencedRelation: "profiles";
            referencedColumns: ["id"];
          },
          {
            foreignKeyName: "rocks_hidden_by_fkey";
            columns: ["hidden_by"];
            isOneToOne: false;
            referencedRelation: "profiles";
            referencedColumns: ["id"];
          },
        ];
      };
      user_roles: {
        Row: {
          created_at: string;
          id: string;
          role: Database["public"]["Enums"]["app_role"];
          user_id: string;
        };
        Insert: {
          created_at?: string;
          id?: string;
          role: Database["public"]["Enums"]["app_role"];
          user_id: string;
        };
        Update: {
          created_at?: string;
          id?: string;
          role?: Database["public"]["Enums"]["app_role"];
          user_id?: string;
        };
        Relationships: [];
      };
    };
    Views: {
      [_ in never]: never;
    };
    Functions: {
      has_role: {
        Args: {
          _role: Database["public"]["Enums"]["app_role"];
          _user_id: string;
        };
        Returns: boolean;
      };
      admin_import: { Args: { _table: string; _rows: Json }; Returns: number };
      are_friends: { Args: { _a: string; _b: string }; Returns: boolean };
      tier_from_avg: { Args: { _avg: number }; Returns: string };
      touch_streak: {
        Args: never;
        Returns: {
          daily_bonus: number;
          last_login_date: string | null;
          streak_best: number;
          streak_current: number;
        }[];
      };
      buy_item: { Args: { _item: string }; Returns: number };
      coop_cancel: { Args: { _mission: string }; Returns: undefined };
      coop_invite: { Args: { _partner: string; _rock: string }; Returns: string };
      coop_respond: { Args: { _accept: boolean; _mission: string }; Returns: string };
      equip_plate: { Args: { _item: string | null }; Returns: undefined };
      leaderboard: {
        Args: never;
        Returns: {
          avatar_url: string | null;
          created: number;
          found: number;
          id: string;
          nickname: string;
          plate_label: string | null;
          plate_style: string | null;
          points: number;
          streak_best: number;
        }[];
      };
      my_wallet: { Args: never; Returns: { balance: number; earned: number; spent: number }[] };
      gang_join: { Args: { _gang: string }; Returns: undefined };
      gang_leave: { Args: never; Returns: undefined };
      gang_kick: { Args: { _user: string }; Returns: undefined };
      gang_promote: { Args: { _user: string }; Returns: undefined };
      gang_challenge: {
        Args: { _target: string; _metric: string; _days: number };
        Returns: string;
      };
      gang_challenge_respond: {
        Args: { _challenge: string; _accept: boolean };
        Returns: undefined;
      };
      gang_challenge_cancel: { Args: { _challenge: string }; Returns: undefined };
      gang_create_for: {
        Args: { _uid: string; _name: string; _description: string; _emblem: string };
        Returns: string;
      };
      gang_update_for: {
        Args: { _uid: string; _name: string; _description: string; _emblem: string };
        Returns: undefined;
      };
      gang_leaderboard: {
        Args: never;
        Returns: {
          average: number;
          boost_until: string | null;
          emblem: string;
          id: string;
          members: number;
          name: string;
          total: number;
        }[];
      };
      my_gang_weekly: {
        Args: never;
        Returns: {
          boost_until: string | null;
          boost_multiplier: number;
          seq: number;
          reward_kind: string;
          reward_value: string | null;
          reward_label: string;
          kind: string;
          progress: number;
          target: number;
          title: string;
          week_end: string;
          week_start: string;
        }[];
      };
      my_gang_challenges: {
        Args: never;
        Returns: {
          created_at: string;
          days: number;
          ends_at: string | null;
          id: string;
          metric: string;
          mine_is_challenger: boolean;
          my_score: number | null;
          other_emblem: string;
          other_gang: string;
          other_name: string;
          other_score: number | null;
          starts_at: string | null;
          status: string;
          won: boolean | null;
          reward_label: string;
        }[];
      };
      gang_chat_allowed: { Args: never; Returns: boolean };
      needs_age_check: { Args: { _uid: string }; Returns: boolean };
      chat_allowed_with: { Args: { _other: string }; Returns: string };
      my_status: {
        Args: never;
        Returns: { activity: number; consented: boolean; email_confirmed: boolean }[];
      };
      prepare_account_deletion: { Args: { _uid: string }; Returns: undefined };
      accept_terms: { Args: { _birth: string; _version: string }; Returns: undefined };
      claim_rewards: {
        Args: never;
        Returns: { icon: string; id: string; kind: string; label: string; style: string }[];
      };
      my_reward_progress: {
        Args: never;
        Returns: { goal: number; item_id: string; progress: number }[];
      };
      user_special_badges: { Args: { _uid: string }; Returns: { item_id: string }[] };
      tier_points: { Args: { _tier: string }; Returns: number };
    };
    Enums: {
      app_role: "admin";
    };
    CompositeTypes: {
      [_ in never]: never;
    };
  };
};

type DatabaseWithoutInternals = Omit<Database, "__InternalSupabase">;

type DefaultSchema = DatabaseWithoutInternals[Extract<keyof Database, "public">];

export type Tables<
  DefaultSchemaTableNameOrOptions extends
    | keyof (DefaultSchema["Tables"] & DefaultSchema["Views"])
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals;
  }
    ? keyof (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
        DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])
    : never) = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals;
}
  ? (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
      DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])[TableName] extends {
      Row: infer R;
    }
    ? R
    : never
  : DefaultSchemaTableNameOrOptions extends keyof (DefaultSchema["Tables"] & DefaultSchema["Views"])
    ? (DefaultSchema["Tables"] & DefaultSchema["Views"])[DefaultSchemaTableNameOrOptions] extends {
        Row: infer R;
      }
      ? R
      : never
    : never;

export type TablesInsert<
  DefaultSchemaTableNameOrOptions extends
    keyof DefaultSchema["Tables"] | { schema: keyof DatabaseWithoutInternals },
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals;
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never) = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals;
}
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Insert: infer I;
    }
    ? I
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
    ? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
        Insert: infer I;
      }
      ? I
      : never
    : never;

export type TablesUpdate<
  DefaultSchemaTableNameOrOptions extends
    keyof DefaultSchema["Tables"] | { schema: keyof DatabaseWithoutInternals },
  TableName extends (DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals;
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never) = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals;
}
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Update: infer U;
    }
    ? U
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
    ? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
        Update: infer U;
      }
      ? U
      : never
    : never;

export type Enums<
  DefaultSchemaEnumNameOrOptions extends
    keyof DefaultSchema["Enums"] | { schema: keyof DatabaseWithoutInternals },
  EnumName extends (DefaultSchemaEnumNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals;
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"]
    : never) = never,
> = DefaultSchemaEnumNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals;
}
  ? DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"][EnumName]
  : DefaultSchemaEnumNameOrOptions extends keyof DefaultSchema["Enums"]
    ? DefaultSchema["Enums"][DefaultSchemaEnumNameOrOptions]
    : never;

export type CompositeTypes<
  PublicCompositeTypeNameOrOptions extends
    keyof DefaultSchema["CompositeTypes"] | { schema: keyof DatabaseWithoutInternals },
  CompositeTypeName extends (PublicCompositeTypeNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals;
  }
    ? keyof DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"]
    : never) = never,
> = PublicCompositeTypeNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals;
}
  ? DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"][CompositeTypeName]
  : PublicCompositeTypeNameOrOptions extends keyof DefaultSchema["CompositeTypes"]
    ? DefaultSchema["CompositeTypes"][PublicCompositeTypeNameOrOptions]
    : never;

export const Constants = {
  public: {
    Enums: {
      app_role: ["admin"],
    },
  },
} as const;
