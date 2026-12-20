__int64 __fastcall sub_18630(__int64 a1)
{
  _QWORD *v1; // x0
  __int64 v2; // x21
  _QWORD *v3; // x19
  __int64 v4; // x2
  _QWORD *v5; // x23
  __int64 v6; // x22
  __int64 v7; // x0
  __int64 v8; // x20
  __int64 v9; // x0
  __int64 v10; // x20
  __int64 result; // x0

  v1 = (_QWORD *)sub_1370(a1);
  v2 = *v1;
  v3 = v1;
  v4 = *v1 - 16LL;
  v5 = (_QWORD *)(*v1 - 8LL);
  *v1 -= 32LL;
  v6 = qword_571A8;
  *(_BYTE *)(v2 - 20) = 0;
  *(_QWORD *)(v2 - 8) = v6;
  v7 = (*((__int64 (__fastcall **)(__int64 *, _QWORD, __int64))off_6B330 + 40))(qword_55FC0, 0, v4);
  if ( v7 != 0 )
  {
    v8 = v7;
    if ( (unsigned __int8)sub_286C4(v7) != 0 && (unsigned __int8)sub_286F0(0x80000000LL) != 0 )
      sub_2824C(0x80000000LL, "Unable to locate VB protocol: %r\n", v8);
LABEL_9:
    result = 0;
    goto LABEL_10;
  }
  v9 = (*(__int64 (**)(void))(*(_QWORD *)(v2 - 16) + 56LL))();
  if ( v9 != 0 )
  {
    v10 = v9;
    if ( (unsigned __int8)sub_286C4(v9) != 0 && (unsigned __int8)sub_286F0(0x80000000LL) != 0 )
      sub_2824C(0x80000000LL, "Error Reading the secure state: %r\n", v10);
    goto LABEL_9;
  }
  result = *(unsigned __int8 *)(v2 - 20);
LABEL_10:
  if ( v6 != *v5 )
  {
    sub_D774(result);
    __udf(0);
  }
  *v3 = v2;
  return result;
}
