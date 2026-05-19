create database mini_social_network;
use	mini_social_network;

create table users(
	user_id INT PRIMARY KEY AUTO_INCREMENT,
	username VARCHAR(50) UNIQUE NOT NULL,
	password VARCHAR(255) NOT NULL,
    email VARCHAR(100) UNIQUE NOT NULL,
	created_at DATETIME DEFAULT CURRENT_TIMESTAMP
);

create table posts(
post_id INT PRIMARY KEY AUTO_INCREMENT,
user_id INT,
content TEXT NOT NULL,
like_count INT DEFAULT 0,
comment_count INT DEFAULT 0,
created_at DATETIME DEFAULT CURRENT_TIMESTAMP,

foreign key (user_id) references users(user_id)
);

ALTER TABLE posts ADD FULLTEXT(content);

-- COMMENTS
CREATE TABLE comments (
    comment_id INT PRIMARY KEY AUTO_INCREMENT,
    user_id INT NOT NULL,
    post_id INT NOT NULL,
    content TEXT NOT NULL,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT fk_comments_user
        FOREIGN KEY (user_id) REFERENCES users(user_id),

    CONSTRAINT fk_comments_post
        FOREIGN KEY (post_id) REFERENCES posts(post_id)
);

-- LIKES
CREATE TABLE likes (
    like_id INT PRIMARY KEY AUTO_INCREMENT,
    user_id INT NOT NULL,
    post_id INT NOT NULL,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT uq_user_post UNIQUE(user_id, post_id),

    CONSTRAINT fk_likes_user
        FOREIGN KEY (user_id) REFERENCES users(user_id),

    CONSTRAINT fk_likes_post
        FOREIGN KEY (post_id) REFERENCES posts(post_id)
);

-- FRIENDS
CREATE TABLE friends (
    friend_ship_id INT PRIMARY KEY AUTO_INCREMENT,
    user_id INT NOT NULL,
    friend_id INT NOT NULL,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT fk_friends_user
        FOREIGN KEY (user_id) REFERENCES users(user_id),

    CONSTRAINT fk_friends_friend
        FOREIGN KEY (friend_id) REFERENCES users(user_id)
);

-- POST LOGS
CREATE TABLE post_logs (
    log_id INT PRIMARY KEY AUTO_INCREMENT,
    post_id INT NOT NULL,
    post_content TEXT NOT NULL,
    deleted_at DATETIME DEFAULT CURRENT_TIMESTAMP
);

-- =========================================
-- 3. MOCK DATA
-- =========================================
INSERT INTO users (username, password, email)
VALUES
('alice', '123456', 'alice@gmail.com'),
('bob', '123456', 'bob@gmail.com'),
('charlie', '123456', 'charlie@gmail.com');

INSERT INTO posts (user_id, content)
VALUES
(1, 'Hello everyone!'),
(2, 'My first post'),
(3, 'Learning MySQL Trigger');

INSERT INTO likes (user_id, post_id)
VALUES
(2,1),
(3,1),
(1,2);

INSERT INTO comments (user_id, post_id, content)
VALUES
(2,1,'Nice post!'),
(3,1,'Great!'),
(1,2,'Welcome Bob');

INSERT INTO friends (user_id, friend_id)
VALUES
(1,2),
(2,3);

-- Chức năng 1
create view view_user_info AS
select user_id, username, email, created_at
from users;

-- Chức năng 2
DELIMITER $$

CREATE PROCEDURE sp_add_user(
    IN p_username VARCHAR(50),
    IN p_password VARCHAR(255),
    IN p_email VARCHAR(100)
)
BEGIN
    IF EXISTS (
        SELECT 1 FROM users 
        WHERE username = p_username OR email = p_email
    ) THEN
        SELECT 'Error: Username or Email already exists' AS message;
    ELSE
        INSERT INTO users(username, password, email)
        VALUES(p_username, p_password, p_email);

        SELECT 'User registered successfully' AS message;
    END IF;
END $$

DELIMITER ;

-- =========================================
-- 6. TRIGGER: TỰ ĐỘNG ĐẾM LIKE
-- =========================================
DELIMITER $$

CREATE TRIGGER tg_after_like_insert
AFTER INSERT ON likes
FOR EACH ROW
BEGIN
    UPDATE posts
    SET like_count = like_count + 1
    WHERE post_id = NEW.post_id;
END $$

CREATE TRIGGER tg_after_like_delete
AFTER DELETE ON likes
FOR EACH ROW
BEGIN
    UPDATE posts
    SET like_count = 
        CASE 
            WHEN like_count > 0 THEN like_count - 1
            ELSE 0
        END
    WHERE post_id = OLD.post_id;
END $$

-- =========================================
-- 7. TRIGGER: TỰ ĐỘNG ĐẾM COMMENT
-- =========================================
CREATE TRIGGER tg_after_comment_insert
AFTER INSERT ON comments
FOR EACH ROW
BEGIN
    UPDATE posts
    SET comment_count = comment_count + 1
    WHERE post_id = NEW.post_id;
END $$

CREATE TRIGGER tg_after_comment_delete
AFTER DELETE ON comments
FOR EACH ROW
BEGIN
    UPDATE posts
    SET comment_count = 
        CASE
            WHEN comment_count > 0 THEN comment_count - 1
            ELSE 0
        END
    WHERE post_id = OLD.post_id;
END $$

-- =========================================
-- 8. STORED PROCEDURE: BÁO CÁO HOẠT ĐỘNG
-- =========================================
CREATE PROCEDURE sp_user_activity_report()
BEGIN
    SELECT 
        u.user_id,
        u.username,
        COUNT(DISTINCT p.post_id) AS total_posts,
        COUNT(DISTINCT l.like_id) AS total_likes,
        COUNT(DISTINCT c.comment_id) AS total_comments
    FROM users u
    LEFT JOIN posts p ON u.user_id = p.user_id
    LEFT JOIN likes l ON u.user_id = l.user_id
    LEFT JOIN comments c ON u.user_id = c.user_id
    GROUP BY u.user_id, u.username;
END $$

-- =========================================
-- 9. STORED PROCEDURE: XÓA USER TOÀN VẸN
-- =========================================
CREATE PROCEDURE sp_delete_user(IN p_user_id INT)
BEGIN
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SELECT 'Delete failed. Transaction rolled back.' AS message;
    END;

    START TRANSACTION;

    -- Xóa likes của user
    DELETE FROM likes WHERE user_id = p_user_id;

    -- Xóa likes trên bài viết của user
    DELETE FROM likes
    WHERE post_id IN (
        SELECT post_id FROM posts WHERE user_id = p_user_id
    );

    -- Xóa comments của user
    DELETE FROM comments WHERE user_id = p_user_id;

    -- Xóa comments trên bài viết của user
    DELETE FROM comments
    WHERE post_id IN (
        SELECT post_id FROM posts WHERE user_id = p_user_id
    );

    -- Xóa bạn bè
    DELETE FROM friends
    WHERE user_id = p_user_id OR friend_id = p_user_id;

    -- Xóa posts
    DELETE FROM posts WHERE user_id = p_user_id;

    -- Xóa user
    DELETE FROM users WHERE user_id = p_user_id;

    COMMIT;

    SELECT 'User deleted successfully' AS message;
END $$

-- =========================================
-- 10. TRIGGER: KIỂM SOÁT KẾT BẠN
-- =========================================
CREATE TRIGGER tg_before_friend_insert
BEFORE INSERT ON friends
FOR EACH ROW
BEGIN
    -- Tự kết bạn
    IF NEW.user_id = NEW.friend_id THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Error: Cannot add yourself as friend';
    END IF;

    -- Trùng dữ liệu
    IF EXISTS (
        SELECT 1 FROM friends
        WHERE user_id = NEW.user_id
        AND friend_id = NEW.friend_id
    ) THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Error: Friendship already exists';
    END IF;

    -- Đảo chiều
    IF EXISTS (
        SELECT 1 FROM friends
        WHERE user_id = NEW.friend_id
        AND friend_id = NEW.user_id
    ) THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Error: Reverse friendship already exists';
    END IF;
END $$

-- =========================================
-- 11. TRIGGER: AUDIT LOG KHI XÓA POST
-- =========================================
CREATE TRIGGER tg_after_post_delete
AFTER DELETE ON posts
FOR EACH ROW
BEGIN
    INSERT INTO post_logs(post_id, post_content, deleted_at)
    VALUES(OLD.post_id, OLD.content, NOW());
END $$

DELIMITER ;
