/*
  # Complete Moderator System and Pending Content Fix

  This migration fixes all issues with the moderator system and pending content workflow.
  It safely handles existing tables and creates missing functionality.

  ## What this migration does:
  1. Creates missing tables with proper constraints
  2. Adds required database functions
  3. Sets up proper RLS policies
  4. Creates audit logging system
  5. Adds helper functions for moderator management

  ## Tables created/updated:
  - moderator_users (for moderator management)
  - pending_stories (for story approval workflow)
  - pending_authors (for author approval workflow)
  - pending_story_parts (for story parts approval)
  - pending_story_categories (junction table)
  - audit_logs (for tracking admin/moderator actions)

  ## Functions created:
  - add_moderator_user() - Creates moderator accounts
  - approve_pending_story() - Approves pending stories
  - approve_pending_author() - Approves pending authors
  - reject_pending_item() - Rejects pending items
  - log_admin_action() - Logs admin/moderator actions
*/

-- Enable UUID extension if not already enabled
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- Create moderator_users table if it doesn't exist
CREATE TABLE IF NOT EXISTS moderator_users (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  email text UNIQUE NOT NULL,
  password_hash text NOT NULL,
  display_name text NOT NULL,
  created_by uuid REFERENCES admin_users(id) ON DELETE SET NULL,
  is_active boolean DEFAULT true,
  created_at timestamptz DEFAULT now(),
  updated_at timestamptz DEFAULT now()
);

-- Create pending_stories table if it doesn't exist
CREATE TABLE IF NOT EXISTS pending_stories (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  title text NOT NULL,
  slug text UNIQUE NOT NULL,
  author_id uuid REFERENCES authors(id) ON DELETE CASCADE,
  cover_image text,
  is_featured boolean DEFAULT false,
  created_by uuid NOT NULL,
  created_by_type text NOT NULL CHECK (created_by_type IN ('admin', 'moderator')),
  status text DEFAULT 'pending' CHECK (status IN ('pending', 'approved', 'rejected')),
  rejection_reason text,
  approved_by uuid REFERENCES admin_users(id) ON DELETE SET NULL,
  approved_at timestamptz,
  created_at timestamptz DEFAULT now(),
  updated_at timestamptz DEFAULT now()
);

-- Create pending_authors table if it doesn't exist
CREATE TABLE IF NOT EXISTS pending_authors (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  username text UNIQUE NOT NULL,
  display_name text NOT NULL,
  bio text,
  avatar text,
  facebook_url text,
  youtube_url text,
  created_by uuid NOT NULL,
  created_by_type text NOT NULL CHECK (created_by_type IN ('admin', 'moderator')),
  status text DEFAULT 'pending' CHECK (status IN ('pending', 'approved', 'rejected')),
  rejection_reason text,
  approved_by uuid REFERENCES admin_users(id) ON DELETE SET NULL,
  approved_at timestamptz,
  created_at timestamptz DEFAULT now(),
  updated_at timestamptz DEFAULT now()
);

-- Create pending_story_parts table if it doesn't exist
CREATE TABLE IF NOT EXISTS pending_story_parts (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  story_id uuid,
  story_type text CHECK (story_type IN ('live', 'pending')),
  part_number integer NOT NULL,
  title text NOT NULL,
  content text NOT NULL,
  created_by uuid NOT NULL,
  created_by_type text NOT NULL CHECK (created_by_type IN ('admin', 'moderator')),
  status text DEFAULT 'pending' CHECK (status IN ('pending', 'approved', 'rejected')),
  rejection_reason text,
  approved_by uuid REFERENCES admin_users(id) ON DELETE SET NULL,
  approved_at timestamptz,
  created_at timestamptz DEFAULT now(),
  updated_at timestamptz DEFAULT now()
);

-- Create pending_story_categories junction table if it doesn't exist
CREATE TABLE IF NOT EXISTS pending_story_categories (
  pending_story_id uuid REFERENCES pending_stories(id) ON DELETE CASCADE,
  category_id uuid REFERENCES categories(id) ON DELETE CASCADE,
  PRIMARY KEY (pending_story_id, category_id)
);

-- Create audit_logs table if it doesn't exist
CREATE TABLE IF NOT EXISTS audit_logs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL,
  user_type text NOT NULL CHECK (user_type IN ('admin', 'moderator')),
  user_email text NOT NULL,
  action text NOT NULL,
  resource_type text NOT NULL,
  resource_id uuid,
  old_data jsonb,
  new_data jsonb,
  ip_address inet,
  user_agent text,
  created_at timestamptz DEFAULT now()
);

-- Enable RLS on all tables
ALTER TABLE moderator_users ENABLE ROW LEVEL SECURITY;
ALTER TABLE pending_stories ENABLE ROW LEVEL SECURITY;
ALTER TABLE pending_authors ENABLE ROW LEVEL SECURITY;
ALTER TABLE pending_story_parts ENABLE ROW LEVEL SECURITY;
ALTER TABLE pending_story_categories ENABLE ROW LEVEL SECURITY;
ALTER TABLE audit_logs ENABLE ROW LEVEL SECURITY;

-- Create RLS policies for moderator_users
DROP POLICY IF EXISTS "Admins can manage moderators" ON moderator_users;
CREATE POLICY "Admins can manage moderators"
  ON moderator_users
  FOR ALL
  TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM admin_users 
      WHERE admin_users.id = auth.uid()
    )
  );

DROP POLICY IF EXISTS "Moderators can view themselves" ON moderator_users;
CREATE POLICY "Moderators can view themselves"
  ON moderator_users
  FOR SELECT
  TO authenticated
  USING (
    id = auth.uid() OR 
    EXISTS (
      SELECT 1 FROM admin_users 
      WHERE admin_users.id = auth.uid()
    )
  );

-- Create RLS policies for pending_stories
DROP POLICY IF EXISTS "Admins and moderators can manage pending stories" ON pending_stories;
CREATE POLICY "Admins and moderators can manage pending stories"
  ON pending_stories
  FOR ALL
  TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM admin_users 
      WHERE admin_users.id = auth.uid()
    ) OR 
    EXISTS (
      SELECT 1 FROM moderator_users 
      WHERE moderator_users.id = auth.uid() AND moderator_users.is_active = true
    )
  );

-- Create RLS policies for pending_authors
DROP POLICY IF EXISTS "Admins and moderators can manage pending authors" ON pending_authors;
CREATE POLICY "Admins and moderators can manage pending authors"
  ON pending_authors
  FOR ALL
  TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM admin_users 
      WHERE admin_users.id = auth.uid()
    ) OR 
    EXISTS (
      SELECT 1 FROM moderator_users 
      WHERE moderator_users.id = auth.uid() AND moderator_users.is_active = true
    )
  );

-- Create RLS policies for pending_story_parts
DROP POLICY IF EXISTS "Admins and moderators can manage pending story parts" ON pending_story_parts;
CREATE POLICY "Admins and moderators can manage pending story parts"
  ON pending_story_parts
  FOR ALL
  TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM admin_users 
      WHERE admin_users.id = auth.uid()
    ) OR 
    EXISTS (
      SELECT 1 FROM moderator_users 
      WHERE moderator_users.id = auth.uid() AND moderator_users.is_active = true
    )
  );

-- Create RLS policies for pending_story_categories
DROP POLICY IF EXISTS "Admins and moderators can manage pending story categories" ON pending_story_categories;
CREATE POLICY "Admins and moderators can manage pending story categories"
  ON pending_story_categories
  FOR ALL
  TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM admin_users 
      WHERE admin_users.id = auth.uid()
    ) OR 
    EXISTS (
      SELECT 1 FROM moderator_users 
      WHERE moderator_users.id = auth.uid() AND moderator_users.is_active = true
    )
  );

-- Create RLS policies for audit_logs
DROP POLICY IF EXISTS "Admins and moderators can view audit logs" ON audit_logs;
CREATE POLICY "Admins and moderators can view audit logs"
  ON audit_logs
  FOR SELECT
  TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM admin_users 
      WHERE admin_users.id = auth.uid()
    ) OR 
    EXISTS (
      SELECT 1 FROM moderator_users 
      WHERE moderator_users.id = auth.uid() AND moderator_users.is_active = true
    )
  );

-- Create updated_at triggers
CREATE OR REPLACE FUNCTION update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
  NEW.updated_at = now();
  RETURN NEW;
END;
$$ language 'plpgsql';

-- Add triggers for updated_at
DROP TRIGGER IF EXISTS update_moderator_users_updated_at ON moderator_users;
CREATE TRIGGER update_moderator_users_updated_at
  BEFORE UPDATE ON moderator_users
  FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

DROP TRIGGER IF EXISTS update_pending_stories_updated_at ON pending_stories;
CREATE TRIGGER update_pending_stories_updated_at
  BEFORE UPDATE ON pending_stories
  FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

DROP TRIGGER IF EXISTS update_pending_authors_updated_at ON pending_authors;
CREATE TRIGGER update_pending_authors_updated_at
  BEFORE UPDATE ON pending_authors
  FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

DROP TRIGGER IF EXISTS update_pending_story_parts_updated_at ON pending_story_parts;
CREATE TRIGGER update_pending_story_parts_updated_at
  BEFORE UPDATE ON pending_story_parts
  FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

-- Function to log admin actions
CREATE OR REPLACE FUNCTION log_admin_action(
  p_user_id uuid,
  p_user_type text,
  p_user_email text,
  p_action text,
  p_resource_type text,
  p_resource_id uuid DEFAULT NULL,
  p_old_data jsonb DEFAULT NULL,
  p_new_data jsonb DEFAULT NULL
)
RETURNS void AS $$
BEGIN
  INSERT INTO audit_logs (
    user_id,
    user_type,
    user_email,
    action,
    resource_type,
    resource_id,
    old_data,
    new_data
  ) VALUES (
    p_user_id,
    p_user_type,
    p_user_email,
    p_action,
    p_resource_type,
    p_resource_id,
    p_old_data,
    p_new_data
  );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Function to add moderator user
CREATE OR REPLACE FUNCTION add_moderator_user(
  p_email text,
  p_password text,
  p_display_name text,
  p_created_by uuid
)
RETURNS uuid AS $$
DECLARE
  v_user_id uuid;
  v_password_hash text;
  v_admin_email text;
BEGIN
  -- Get admin email for logging
  SELECT email INTO v_admin_email FROM admin_users WHERE id = p_created_by;
  
  -- Create auth user
  INSERT INTO auth.users (
    instance_id,
    id,
    aud,
    role,
    email,
    encrypted_password,
    email_confirmed_at,
    created_at,
    updated_at,
    raw_app_meta_data,
    raw_user_meta_data,
    is_super_admin,
    confirmation_token,
    email_change,
    email_change_token_new,
    recovery_token
  ) VALUES (
    '00000000-0000-0000-0000-000000000000',
    gen_random_uuid(),
    'authenticated',
    'authenticated',
    p_email,
    crypt(p_password, gen_salt('bf')),
    now(),
    now(),
    now(),
    '{"provider": "email", "providers": ["email"]}',
    '{}',
    false,
    '',
    '',
    '',
    ''
  ) RETURNING id INTO v_user_id;

  -- Create moderator record
  INSERT INTO moderator_users (
    id,
    email,
    password_hash,
    display_name,
    created_by
  ) VALUES (
    v_user_id,
    p_email,
    crypt(p_password, gen_salt('bf')),
    p_display_name,
    p_created_by
  );

  -- Log the action
  PERFORM log_admin_action(
    p_created_by,
    'admin',
    v_admin_email,
    'CREATE',
    'moderator_users',
    v_user_id,
    NULL,
    jsonb_build_object('email', p_email, 'display_name', p_display_name)
  );

  RETURN v_user_id;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Function to approve pending story
CREATE OR REPLACE FUNCTION approve_pending_story(
  p_pending_story_id uuid,
  p_approved_by uuid
)
RETURNS uuid AS $$
DECLARE
  v_pending_story pending_stories%ROWTYPE;
  v_new_story_id uuid;
  v_part_record RECORD;
  v_category_record RECORD;
  v_admin_email text;
BEGIN
  -- Get pending story
  SELECT * INTO v_pending_story FROM pending_stories WHERE id = p_pending_story_id;
  
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Pending story not found';
  END IF;

  -- Get admin email for logging
  SELECT email INTO v_admin_email FROM admin_users WHERE id = p_approved_by;

  -- Create the actual story
  INSERT INTO stories (
    title,
    slug,
    author_id,
    cover_image,
    is_featured,
    published_date
  ) VALUES (
    v_pending_story.title,
    v_pending_story.slug,
    v_pending_story.author_id,
    v_pending_story.cover_image,
    v_pending_story.is_featured,
    now()
  ) RETURNING id INTO v_new_story_id;

  -- Copy story parts
  FOR v_part_record IN 
    SELECT * FROM pending_story_parts 
    WHERE story_id = p_pending_story_id AND story_type = 'pending'
  LOOP
    INSERT INTO story_parts (
      story_id,
      part_number,
      title,
      content,
      published_date
    ) VALUES (
      v_new_story_id,
      v_part_record.part_number,
      v_part_record.title,
      v_part_record.content,
      now()
    );
  END LOOP;

  -- Copy categories
  FOR v_category_record IN 
    SELECT category_id FROM pending_story_categories 
    WHERE pending_story_id = p_pending_story_id
  LOOP
    INSERT INTO story_categories (story_id, category_id)
    VALUES (v_new_story_id, v_category_record.category_id);
  END LOOP;

  -- Update pending story status
  UPDATE pending_stories 
  SET 
    status = 'approved',
    approved_by = p_approved_by,
    approved_at = now()
  WHERE id = p_pending_story_id;

  -- Log the action
  PERFORM log_admin_action(
    p_approved_by,
    'admin',
    v_admin_email,
    'APPROVE',
    'pending_stories',
    p_pending_story_id,
    NULL,
    jsonb_build_object('new_story_id', v_new_story_id, 'title', v_pending_story.title)
  );

  RETURN v_new_story_id;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Function to approve pending author
CREATE OR REPLACE FUNCTION approve_pending_author(
  p_pending_author_id uuid,
  p_approved_by uuid
)
RETURNS uuid AS $$
DECLARE
  v_pending_author pending_authors%ROWTYPE;
  v_new_author_id uuid;
  v_admin_email text;
BEGIN
  -- Get pending author
  SELECT * INTO v_pending_author FROM pending_authors WHERE id = p_pending_author_id;
  
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Pending author not found';
  END IF;

  -- Get admin email for logging
  SELECT email INTO v_admin_email FROM admin_users WHERE id = p_approved_by;

  -- Create the actual author
  INSERT INTO authors (
    username,
    display_name,
    bio,
    avatar,
    facebook_url,
    youtube_url,
    joined_date
  ) VALUES (
    v_pending_author.username,
    v_pending_author.display_name,
    v_pending_author.bio,
    v_pending_author.avatar,
    v_pending_author.facebook_url,
    v_pending_author.youtube_url,
    now()
  ) RETURNING id INTO v_new_author_id;

  -- Update pending author status
  UPDATE pending_authors 
  SET 
    status = 'approved',
    approved_by = p_approved_by,
    approved_at = now()
  WHERE id = p_pending_author_id;

  -- Log the action
  PERFORM log_admin_action(
    p_approved_by,
    'admin',
    v_admin_email,
    'APPROVE',
    'pending_authors',
    p_pending_author_id,
    NULL,
    jsonb_build_object('new_author_id', v_new_author_id, 'username', v_pending_author.username)
  );

  RETURN v_new_author_id;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Function to reject pending item
CREATE OR REPLACE FUNCTION reject_pending_item(
  p_table_name text,
  p_item_id uuid,
  p_rejection_reason text,
  p_rejected_by uuid
)
RETURNS void AS $$
DECLARE
  v_admin_email text;
  v_sql text;
BEGIN
  -- Get admin email for logging
  SELECT email INTO v_admin_email FROM admin_users WHERE id = p_rejected_by;

  -- Validate table name
  IF p_table_name NOT IN ('pending_stories', 'pending_authors', 'pending_story_parts') THEN
    RAISE EXCEPTION 'Invalid table name';
  END IF;

  -- Update the record
  v_sql := format('
    UPDATE %I 
    SET 
      status = ''rejected'',
      rejection_reason = $1,
      approved_by = $2,
      approved_at = now()
    WHERE id = $3
  ', p_table_name);
  
  EXECUTE v_sql USING p_rejection_reason, p_rejected_by, p_item_id;

  -- Log the action
  PERFORM log_admin_action(
    p_rejected_by,
    'admin',
    v_admin_email,
    'REJECT',
    p_table_name,
    p_item_id,
    NULL,
    jsonb_build_object('rejection_reason', p_rejection_reason)
  );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Function to increment story views (if not exists)
CREATE OR REPLACE FUNCTION increment_story_views(story_id uuid)
RETURNS void AS $$
BEGIN
  UPDATE stories 
  SET views = views + 1 
  WHERE id = story_id;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Function to increment part views (if not exists)
CREATE OR REPLACE FUNCTION increment_part_views(part_id uuid)
RETURNS void AS $$
BEGIN
  UPDATE story_parts 
  SET views = views + 1 
  WHERE id = part_id;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Function to add admin user (helper function)
CREATE OR REPLACE FUNCTION add_admin_user(p_email text)
RETURNS uuid AS $$
DECLARE
  v_user_id uuid;
BEGIN
  -- Get user ID from auth.users
  SELECT id INTO v_user_id FROM auth.users WHERE email = p_email;
  
  IF NOT FOUND THEN
    RAISE EXCEPTION 'User with email % not found in auth.users', p_email;
  END IF;

  -- Insert into admin_users if not exists
  INSERT INTO admin_users (id, email)
  VALUES (v_user_id, p_email)
  ON CONFLICT (id) DO NOTHING;

  RETURN v_user_id;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Grant necessary permissions
GRANT USAGE ON SCHEMA public TO authenticated;
GRANT ALL ON ALL TABLES IN SCHEMA public TO authenticated;
GRANT ALL ON ALL SEQUENCES IN SCHEMA public TO authenticated;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA public TO authenticated;