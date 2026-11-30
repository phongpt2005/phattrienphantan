import { IsString, IsOptional, IsEnum, IsInt, MinLength, MaxLength } from 'class-validator';
import { Type, Transform } from 'class-transformer';

/** Phạm vi tài liệu lưu trong CSDL. Giao diện dùng tên nghiệp vụ COMPANY / CONFIDENTIAL (xem normalizeAccessLevel). */
export enum AccessLevel {
  PUBLIC = 'PUBLIC', // Toàn doanh nghiệp
  DEPARTMENT = 'DEPARTMENT', // Nội bộ phòng ban
  PRIVATE = 'PRIVATE', // Mật
}

/** COMPANY -> PUBLIC, CONFIDENTIAL -> PRIVATE; giá trị khác giữ nguyên để IsEnum kiểm. */
export const normalizeAccessLevel = ({ value }: { value: unknown }) => {
  const v = typeof value === 'string' ? value.trim().toUpperCase() : value;
  return v === 'COMPANY' ? AccessLevel.PUBLIC : v === 'CONFIDENTIAL' ? AccessLevel.PRIVATE : v;
};

/** Quy tắc nghiệp vụ: chỉ Ban Giám đốc (vai trò ADMIN trong JWT) được đặt phạm vi khác Nội bộ phòng ban. */
export const SCOPE_EXECUTIVE_ONLY_MESSAGE =
  'Chỉ Ban Giám đốc được đặt phạm vi Toàn doanh nghiệp hoặc Mật. Tài liệu của phòng ban dùng phạm vi Nội bộ phòng ban; phòng khác muốn xem thì xin quyền và được trưởng phòng duyệt.';

export class CreateDocumentDto {
  @IsString()
  @MinLength(3, { message: 'Tiêu đề tài liệu phải có ít nhất 3 ký tự' })
  @MaxLength(255, { message: 'Tiêu đề không được vượt quá 255 ký tự' })
  title: string;

  @IsOptional()
  @IsString()
  @MaxLength(1000)
  description?: string;

  @IsOptional()
  @Type(() => Number)
  @IsInt()
  categoryId?: number;

  @IsOptional()
  tags?: string; // Chuỗi thẻ ngăn cách bởi dấu phẩy, vd: "hợp đồng, 2024, nhân sự"

  @IsOptional()
  @Transform(normalizeAccessLevel)
  @IsEnum(AccessLevel)
  accessLevel?: AccessLevel = AccessLevel.DEPARTMENT;

  @IsOptional()
  @Type(() => Number)
  userId?: number = 1; // Default admin user ID (sẽ lấy từ JWT trong Phase 5)
}
