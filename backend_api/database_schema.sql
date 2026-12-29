CREATE TABLE IF NOT EXISTS public.users (
    id SERIAL NOT NULL,
    full_name character varying(100) NOT NULL,
    email character varying(150) NOT NULL,
    password_hash text NOT NULL,
    created_at timestamp without time zone DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT users_pkey PRIMARY KEY (id),
    CONSTRAINT users_email_key UNIQUE (email)
);

CREATE TABLE IF NOT EXISTS public.subjects (
    id SERIAL NOT NULL,
    user_id integer NOT NULL,
    subject_code character varying(20),
    subject_name character varying(100) NOT NULL,
    CONSTRAINT subjects_pkey PRIMARY KEY (id),
    CONSTRAINT subjects_user_id_fkey FOREIGN KEY (user_id)
        REFERENCES public.users(id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS public.tasks (
    id SERIAL NOT NULL,
    user_id integer NOT NULL,
    subject_id integer,
    title character varying(200) NOT NULL,
    description text,
    priority character varying(10) DEFAULT 'medium' NOT NULL,
    status character varying(10) DEFAULT 'todo' NOT NULL,
    is_pinned boolean DEFAULT false,
    due_date timestamp without time zone,
    created_at timestamp without time zone DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT tasks_pkey PRIMARY KEY (id),
    CONSTRAINT tasks_priority_check CHECK (priority IN ('low', 'medium', 'high')),
    CONSTRAINT tasks_status_check CHECK (status IN ('todo', 'doing', 'done')),
    CONSTRAINT tasks_user_id_fkey FOREIGN KEY (user_id)
        REFERENCES public.users(id) ON DELETE CASCADE,
    CONSTRAINT tasks_subject_id_fkey FOREIGN KEY (subject_id)
        REFERENCES public.subjects(id) ON DELETE SET NULL
);
CREATE TABLE IF NOT EXISTS public.password_reset_codes (
    id SERIAL NOT NULL,
    user_id integer NOT NULL,
    code_hash text NOT NULL,
    expires_at timestamp without time zone NOT NULL,
    attempts integer DEFAULT 0 NOT NULL,
    is_used boolean DEFAULT false NOT NULL,
    created_at timestamp without time zone DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT password_reset_codes_pkey PRIMARY KEY (id),
    CONSTRAINT password_reset_codes_user_id_fkey FOREIGN KEY (user_id)
        REFERENCES public.users(id) ON DELETE CASCADE
);

CREATE INDEX IF NOT EXISTS idx_password_reset_codes_user_id
    ON public.password_reset_codes (user_id);