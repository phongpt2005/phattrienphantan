import React, { createContext, useContext, useState, useEffect } from 'react';
import { UserSession, UserRole } from '../types';
import { authApi, setAuthToken, SESSION_EXPIRED_EVENT } from '../services/api';

/** Thời điểm hết hạn (ms) đọc từ phần thân JWT; không đọc được thì null. Chỉ để báo sớm, máy chủ vẫn là nơi kiểm. */
const tokenExpiry = (token: string): number | null => {
  try {
    const payload = JSON.parse(atob(token.split('.')[1].replace(/-/g, '+').replace(/_/g, '/')));
    return typeof payload.exp === 'number' ? payload.exp * 1000 : null;
  } catch {
    return null;
  }
};
const EXPIRED_MESSAGE = 'Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.';

interface AuthContextType {
  user: UserSession | null;
  isAuthenticated: boolean;
  /** Đang khôi phục phiên khi mở trang (chỉ dùng cho màn chờ khởi động) */
  isLoading: boolean;
  /** Đang gửi yêu cầu đăng nhập: form vẫn hiển thị để báo lỗi nếu có */
  isSigningIn: boolean;
  login: (dept: string, username: string, password: string, isExecutive?: boolean) => Promise<{ success: boolean; message?: string }>;
  logout: () => void;
  /** Lý do vừa bị đưa về trang đăng nhập (vd phiên hết hạn), để màn đăng nhập hiển thị */
  sessionNotice: string | null;
}

const AuthContext = createContext<AuthContextType>({
  user: null,
  isAuthenticated: false,
  isLoading: true,
  isSigningIn: false,
  login: async () => ({ success: false }),
  logout: () => {},
  sessionNotice: null,
});

export const AuthProvider: React.FC<{ children: React.ReactNode }> = ({ children }) => {
  const [user, setUser] = useState<UserSession | null>(null);
  const [isLoading, setIsLoading] = useState<boolean>(true);
  const [isSigningIn, setIsSigningIn] = useState<boolean>(false);
  const [sessionNotice, setSessionNotice] = useState<string | null>(null);

  // Khôi phục session từ localStorage khi reload trang
  useEffect(() => {
    try {
      const savedToken = localStorage.getItem('dms_token');
      const savedSessionStr = localStorage.getItem('dms_session');
      if (savedToken && savedSessionStr) {
        const exp = tokenExpiry(savedToken);
        if (exp !== null && exp <= Date.now()) {
          // Phiên cũ đã hết hạn: không khôi phục (trước đây vẫn vào được giao diện nhưng mọi yêu cầu đều bị từ chối)
          localStorage.removeItem('dms_token');
          localStorage.removeItem('dms_session');
          setSessionNotice(EXPIRED_MESSAGE);
        } else {
          const savedSession = JSON.parse(savedSessionStr) as UserSession;
          setAuthToken(savedToken);
          setUser(savedSession);
        }
      }
    } catch (e) {
      console.warn('Không thể khôi phục phiên đăng nhập cũ:', e);
      localStorage.removeItem('dms_token');
      localStorage.removeItem('dms_session');
    } finally {
      setIsLoading(false);
    }
  }, []);

  const login = async (
    dept: string,
    username: string,
    password: string,
    isExecutive = false,
  ): Promise<{ success: boolean; message?: string }> => {
    setIsSigningIn(true);
    try {
      const res = await authApi.login(dept, { username, password });
      const token = res.accessToken || res.token;

      if (!token) {
        throw new Error('Không nhận được mã xác thực token từ máy chủ.');
      }

      // Ban Giám đốc (EXECUTIVE) = vai trò ADMIN do server xác nhận trong token,
      // KHÔNG còn phụ thuộc nút bấm ở giao diện (tham số isExecutive bị bỏ qua).
      const executive = res.user?.role === 'ADMIN';
      let finalRole: UserRole = 'STAFF';
      if (executive) {
        finalRole = 'EXECUTIVE';
      } else if (res.user?.role === 'MANAGER' || res.user?.role === 'ADMIN') {
        finalRole = 'MANAGER';
      } else {
        finalRole = 'STAFF';
      }

      const session: UserSession = {
        userId: res.user?.userId ? Number(res.user.userId) : undefined,
        username: res.user?.username || username,
        fullName: executive
          ? 'Ban Giám Đốc Điều Hành'
          : res.user?.fullName || (finalRole === 'MANAGER' ? 'Trưởng Phòng' : 'Nhân Viên'),
        departmentCode: res.user?.departmentCode || dept,
        role: finalRole,
        token,
        isExecutive: executive,
      };

      setAuthToken(token);
      localStorage.setItem('dms_session', JSON.stringify(session));
      setUser(session);
      setSessionNotice(null);
      return { success: true };
    } catch (err: any) {
      const errorMsg =
        err.response?.data?.message ||
        (typeof err.response?.data === 'string' ? err.response.data : null) ||
        err.message ||
        'Đăng nhập không thành công. Vui lòng kiểm tra lại thông tin.';
      return { success: false, message: errorMsg };
    } finally {
      setIsSigningIn(false);
    }
  };

  const logout = () => {
    setAuthToken(null);
    localStorage.removeItem('dms_session');
    setUser(null);
  };

  // Máy chủ trả 401 (phiên hết hạn hoặc bị thu hồi): về trang đăng nhập kèm lý do, không để giao diện trống hoặc báo lỗi khó hiểu
  useEffect(() => {
    const onExpired = () => {
      setAuthToken(null);
      localStorage.removeItem('dms_session');
      setUser(null);
      setSessionNotice(EXPIRED_MESSAGE);
    };
    window.addEventListener(SESSION_EXPIRED_EVENT, onExpired);
    return () => window.removeEventListener(SESSION_EXPIRED_EVENT, onExpired);
  }, []);

  // Hết hạn trong lúc đang mở trang: tự đăng xuất đúng lúc hết hạn
  useEffect(() => {
    if (!user?.token) return;
    const exp = tokenExpiry(user.token);
    if (exp === null) return;
    const t = setTimeout(() => window.dispatchEvent(new Event(SESSION_EXPIRED_EVENT)), Math.max(0, exp - Date.now()));
    return () => clearTimeout(t);
  }, [user?.token]);

  return (
    <AuthContext.Provider
      value={{
        user,
        isAuthenticated: !!user && !!user.token,
        isLoading,
        isSigningIn,
        login,
        logout,
        sessionNotice,
      }}
    >
      {children}
    </AuthContext.Provider>
  );
};

export const useAuth = () => useContext(AuthContext);
